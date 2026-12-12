"""Train and save the base model:   python train.py
Also prints accuracy on data/test_unseen.csv (entries not used for training)."""
import joblib
import pandas as pd
from sklearn.metrics import classification_report

import ml_categorizer as ml

df = ml.load_training()
pipe = ml.train(df)
joblib.dump(pipe, ml.MODEL_PATH)
print(f"Trained on {len(df)} examples, {df['label'].nunique()} classes -> model.joblib")

test = pd.read_csv("data/test_unseen.csv")
test["pred"] = [p.split("|")[1] for p in pipe.predict(test["text"])]
print(f"Accuracy on {len(test)} test entries: {(test.category == test.pred).mean():.1%}")
for _, r in test[test.category != test.pred].iterrows():
    print(f"  MISS: {r.text!r}: expected {r.category}, got {r.pred}")
print(classification_report(test.category, test.pred, zero_division=0))
