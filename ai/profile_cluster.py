"""K-Means financial profile (the "AI" part of AI Financial Profile Analysis).

No FastAPI in here, so it is easy to test on its own.

How it works (simple version):
  1. Turn this month into 4 ratios, so a big income and a small income can be
     compared fairly:
        savings_rate = savings / income
        spend_rate   = expenses / income
        debt_rate    = debt payments / income
        top_share    = biggest category / expenses
  2. profile_model.joblib holds a K-Means model that already learned 6 groups
     (see train_profile.py). Each group has a name, e.g. "Super Saver".
  3. The new month goes to the nearest group. That group's name is the label.

If the model file is missing or anything fails, classify() returns None and
financial_profile.py falls back to the old rules. The AI can never break /profile.
"""
from __future__ import annotations

import os

import joblib
import numpy as np

MODEL_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "profile_model.joblib")
FEATURES = ["savings_rate", "spend_rate", "debt_rate", "top_share"]


def _clip(x: float, lo: float, hi: float) -> float:
    return max(lo, min(hi, x))


def make_features(income: float, expenses: float, savings: float, debt: float,
                  category_spend: dict[str, float] | None) -> list[float]:
    """This month's numbers -> the 4 ratios the model understands."""
    top = 0.0
    if expenses > 0 and category_spend:
        top = max(category_spend.values()) / expenses
    return [
        _clip(savings / income, 0, 2),
        _clip(expenses / income, 0, 2),   # above 1 = spent more than earned
        _clip(debt / income, 0, 2),
        _clip(top, 0, 1),
    ]


# One sentence per label. {s} {e} {d} are percentages, {who} = income/allowance.
SUMMARY = {
    "Super Saver": "You save {s}% of your {who} and spend {e}%. You are saving far more than most people.",
    "Balanced Saver": "You save {s}% of your {who} and spend {e}%. A healthy balance.",
    "Steady Spender": "You save {s}% of your {who} and spend {e}%. Most of your {who} goes out each month.",
    "Big Spender": "You save only {s}% of your {who} and spend {e}%. Almost nothing is left over.",
    "Overspender": "You spent {e}% of your {who} this month, more than you had.",
    "Debt-Heavy": "Debt payments take {d}% of your {who}, which limits what you can save.",
}

_model = None  # loaded once, then reused


def _load():
    global _model
    if _model is None:
        _model = joblib.load(MODEL_PATH)
    return _model


def classify(features: list[float], who: str = "income") -> tuple[str, str] | None:
    """Return (label, summary) or None when the AI is not available."""
    try:
        m = _load()
        x = m["scaler"].transform(np.array([features]))
        cluster = int(m["kmeans"].predict(x)[0])
        label = m["names"][cluster]
        s, e, d, _ = features
        summary = SUMMARY[label].format(
            s=round(s * 100), e=round(e * 100), d=round(d * 100), who=who)
        return label, summary
    except Exception:
        return None
