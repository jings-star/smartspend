"""AI category prediction with scikit-learn.

Pipeline: TF-IDF (character 2-5-grams + word 1-2-grams) -> Logistic Regression.
Character n-grams let the model handle typos and merchants it has never seen
("starbuk coffee", "mcd pj"), which a fixed keyword list cannot do.

Each class is "<type>|<category>", e.g. "expense|Food", "income|Salary", so the
same model also decides income vs expense.

Personalisation: the categories a user picked before (Firestore
users/{uid}/categoryMemory) are added to the training data with a higher
weight, so every user gets their own model on top of the shared one.
"""
import os
import re
import threading

import joblib
import pandas as pd
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.pipeline import FeatureUnion, Pipeline

HERE = os.path.dirname(os.path.abspath(__file__))
DATA_PATH = os.path.join(HERE, "data", "training_data.csv")
MODEL_PATH = os.path.join(HERE, "model.joblib")
USER_WEIGHT = 5.0          # a user's own correction counts 5x a base example
MIN_CONFIDENCE = 0.30      # below this the server says "I don't know"

_AMOUNT_RE = re.compile(r"(?:rm|myr|\$)\s*\d+(?:[.,]\d+)?|\d+(?:[.,]\d+)?\s*(?:rm|myr|ringgit)\b", re.I)


def clean(text: str) -> str:
    """Lower-case and drop amounts / digits so only the words are classified."""
    t = _AMOUNT_RE.sub(" ", text.lower())
    t = re.sub(r"\d+(?:[.,]\d+)?", " ", t)
    t = re.sub(r"[^a-z&' +-]", " ", t)
    return re.sub(r"\s+", " ", t).strip()


def _pipeline() -> Pipeline:
    features = FeatureUnion([
        ("char", TfidfVectorizer(analyzer="char_wb", ngram_range=(2, 5),
                                 sublinear_tf=True, preprocessor=clean)),
        ("word", TfidfVectorizer(analyzer="word", ngram_range=(1, 2),
                                 sublinear_tf=True, preprocessor=clean)),
    ])
    return Pipeline([("tfidf", features),
                     ("clf", LogisticRegression(C=20, max_iter=2000))])


def load_training(path: str = DATA_PATH) -> pd.DataFrame:
    df = pd.read_csv(path)
    df["label"] = df["type"] + "|" + df["category"]
    return df[["text", "label"]]


def train(df: pd.DataFrame, weights=None) -> Pipeline:
    pipe = _pipeline()
    kw = {"clf__sample_weight": weights} if weights is not None else {}
    pipe.fit(df["text"], df["label"], **kw)
    return pipe


class Categorizer:
    def __init__(self):
        self._lock = threading.Lock()
        self._base_df = load_training()
        if os.path.exists(MODEL_PATH):
            self._base = joblib.load(MODEL_PATH)
        else:                                   # first run: train and save
            self._base = train(self._base_df)
            joblib.dump(self._base, MODEL_PATH)
        self._users = {}                        # uid -> personalised pipeline

    # ---- personalisation -------------------------------------------------
    def forget_user(self, uid: str):
        """Call after /learn so the next prediction retrains with the new example."""
        with self._lock:
            self._users.pop(uid, None)

    def _model_for(self, uid, load_user_rows):
        """load_user_rows(uid) -> list of (title, category, type). Called only on a cache miss."""
        if not uid:
            return self._base, "model"
        with self._lock:
            if uid in self._users:
                pipe = self._users[uid]
                return pipe, ("personalised-model" if pipe is not self._base else "model")
        try:
            rows = load_user_rows(uid) or []
        except Exception:
            rows = []
        if not rows:
            pipe = self._base
        else:
            u = pd.DataFrame(
                [{"text": t, "label": f"{ty}|{c}"} for t, c, ty in rows])
            df = pd.concat([self._base_df, u], ignore_index=True)
            w = [1.0] * len(self._base_df) + [USER_WEIGHT] * len(u)
            pipe = train(df, w)
        with self._lock:
            self._users[uid] = pipe
        return pipe, ("personalised-model" if rows else "model")

    # ---- prediction ------------------------------------------------------
    def predict(self, text, uid, load_user_rows, resolve, expense_names=None, income_names=None):
        """Returns (type, category_or_None, confidence, source).

        resolve(category, available_names) maps a predicted category onto one
        the user really has (see FALLBACKS in main.py), or None.
        """
        if not clean(text):
            return "expense", None, 0.0, "none"
        pipe, source = self._model_for(uid, load_user_rows)
        probs = pipe.predict_proba([text])[0]
        order = probs.argsort()[::-1]

        top_type = pipe.classes_[order[0]].split("|", 1)[0]
        avail = income_names if top_type == "income" else expense_names

        # best-scoring class of the winning type that this user actually has
        for i in order:
            typ, cat = pipe.classes_[i].split("|", 1)
            if typ != top_type:
                continue
            conf = float(probs[i])
            if conf < MIN_CONFIDENCE:
                break
            found = resolve(cat, avail)
            if found:
                return typ, found, round(conf, 3), source
        return top_type, None, round(float(probs[order[0]]), 3), source
