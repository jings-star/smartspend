"""Tests for the budget style recommender:   python -m pytest test_style_recommendation.py -q
(or just: python test_style_recommendation.py)"""
import warnings
warnings.filterwarnings("ignore")

from financial_profile import ProfileRequest, STYLE_FOR_LABEL, build_profile

STYLES = {"50 / 30 / 20 Rule", "Zero-Based Budgeting", "Pay Yourself First", "Envelope Method"}


def month(user_type, income, cats, debt=0, count=6):
    spend = sum(cats.values())
    return build_profile(ProfileRequest(
        user_type=user_type, monthly_income=income, monthly_expenses=spend,
        monthly_savings=max(income - spend, 0), debt_payments=debt,
        category_spend=cats, expense_count=count))


def test_every_label_maps_to_a_real_style():
    assert set(STYLE_FOR_LABEL.values()) <= STYLES


def test_super_saver_gets_pay_yourself_first():
    r = month("Student", 1000, {"Food": 300, "Transport": 200, "Fun": 100})
    assert (r.label, r.recommended_style) == ("Super Saver", "Pay Yourself First")
    assert r.style_reason


def test_balanced_saver_gets_50_30_20():
    r = month("Student", 1000, {"Food": 300, "Transport": 250, "Fun": 230})
    assert (r.label, r.recommended_style) == ("Balanced Saver", "50 / 30 / 20 Rule")


def test_big_spender_gets_envelope():
    r = month("Student", 1000, {"Food": 500, "Transport": 300, "Fun": 180})
    assert (r.label, r.recommended_style) == ("Big Spender", "Envelope Method")


def test_overspender_gets_envelope():
    r = month("Student", 1000, {"Food": 600, "Shopping": 700})
    assert (r.label, r.recommended_style) == ("Overspender", "Envelope Method")


def test_debt_heavy_gets_zero_based():
    r = month("Working Adult", 5000, {"Loan Repayment": 2000, "Rent": 1500, "Food": 700}, debt=2000)
    assert (r.label, r.recommended_style) == ("Debt-Heavy", "Zero-Based Budgeting")


def test_no_income_gives_no_recommendation():
    r = build_profile(ProfileRequest(user_type="Student", monthly_income=0))
    assert r.label == "Getting Started" and r.recommended_style is None and r.style_reason == ""


def test_too_few_expenses_gives_no_recommendation():
    r = month("Student", 1000, {"Food": 100}, count=2)
    assert r.label == "Getting Started" and r.recommended_style is None


if __name__ == "__main__":
    for name, fn in list(globals().items()):
        if name.startswith("test_"):
            fn()
            print("ok  ", name)
