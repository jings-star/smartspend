"""Role-aware financial profile for SmartSpend.

Plug into your existing server (the one that has /categorize, /learn, /chat):

    from financial_profile import router as profile_router, system_prompt, UserType
    app.include_router(profile_router)

The same numbers are judged differently depending on user_type:
  Student        -> save 10%, advice about stretching the allowance
  Working Adult  -> save 20%, emergency fund of 3-6 months of expenses,
                    debt payments as a share of income

The profile LABEL (e.g. "Balanced Saver") also depends on the user type: saving
12% of income is "Balanced Saver" for a student (target 10%) but only
"Steady Spender" for a working adult (target 20%).

The thresholds are common rules of thumb, not personal financial advice.
Change them in RULES.
"""
from enum import Enum
from typing import Literal

from fastapi import APIRouter
from pydantic import BaseModel, Field, field_validator

import profile_cluster  # K-Means profile (falls back to the rules if unavailable)

router = APIRouter()


class UserType(str, Enum):
    student = "Student"
    working_adult = "Working Adult"


RULES = {
    UserType.student: {"savings_target": 0.10},
    UserType.working_adult: {
        "savings_target": 0.20,
        "emergency_months_min": 3,
        "emergency_months_max": 6,
        "debt_share_comfortable": 0.15,
        "debt_share_max": 0.35,
    },
}

# Fewer expenses than this and the month is too empty to judge fairly.
MIN_EXPENSES = 3

# Same text can be given to the chat model so chat and profile agree.
ROLE_GUIDANCE = {
    UserType.student: (
        "The user is a student living on an allowance. Focus on stretching the "
        "allowance, weekly spending limits and small habits. Suggest saving "
        "about 10% of income. Do not talk about mortgages or investing."
    ),
    UserType.working_adult: (
        "The user is a working adult. Focus on a 20% savings rate, an emergency "
        "fund of 3-6 months of expenses, and keeping debt payments a small "
        "share of income."
    ),
}


def system_prompt(user_type: UserType) -> str:
    return (
        "You are SmartSpend's money assistant. Be practical and concise. "
        + ROLE_GUIDANCE[user_type]
    )


class ProfileRequest(BaseModel):
    user_type: UserType = UserType.student
    currency: str = "MYR"
    monthly_income: float = Field(0, ge=0)
    monthly_expenses: float = Field(0, ge=0)
    monthly_savings: float = Field(0, ge=0)  # moved to savings/goals this month
    debt_payments: float = Field(0, ge=0)
    emergency_fund: float | None = Field(None, ge=0)  # None = not tracked: metric skipped
    category_spend: dict[str, float] = {}
    # Number of expense transactions this month. None = unknown (no minimum applied).
    expense_count: int | None = Field(None, ge=0)

    @field_validator("user_type", mode="before")
    @classmethod
    def _lenient_user_type(cls, v):
        """Accept 'student', 'working_adult', 'Working adult'. Unknown -> Student,
        the same default the app uses, so an odd value never breaks the AI tab."""
        if isinstance(v, UserType):
            return v
        key = str(v).strip().lower().replace("_", " ")
        for member in UserType:
            if member.value.lower() == key:
                return member
        return UserType.student


class Metric(BaseModel):
    key: str
    label: str
    value: float
    target: float | None = None
    status: Literal["good", "watch", "risk", "info"]


class ProfileResponse(BaseModel):
    user_type: UserType
    label: str  # the profile type, e.g. "Balanced Saver"
    summary: str  # one sentence that explains the label
    metrics: list[Metric]
    tips: list[str]  # profile advice (savings, emergency fund, debt)
    budget_tips: list[str] = []  # spending-plan advice, shown on the Budget screen
    # Budgeting style that suits this profile (None = not enough data yet).
    recommended_style: str | None = None
    style_reason: str = ""
    method: str = "rules"  # "kmeans" when the AI model chose the label


# ---------------------------------------------------------------------------
# Budget style recommender.
# The K-Means model decides the spending PROFILE (the label). This table, which
# is my own design and not learned from data, maps each profile to the
# budgeting style that usually helps that kind of spender. The style names must
# match PreferencesStore.budgetStyles in the Flutter app exactly.
# ---------------------------------------------------------------------------
STYLE_FOR_LABEL = {
    "Super Saver": "Pay Yourself First",
    "Balanced Saver": "50 / 30 / 20 Rule",
    "Steady Spender": "Zero-Based Budgeting",
    "Big Spender": "Envelope Method",
    "Overspender": "Envelope Method",
    "Debt-Heavy": "Zero-Based Budgeting",
}

STYLE_REASON = {
    "Super Saver": "You already save a lot. Pay Yourself First locks that saving "
                   "in before you spend anything.",
    "Balanced Saver": "Your saving and spending are in balance. The 50/30/20 rule "
                      "keeps that split steady every month.",
    "Steady Spender": "Most of your money goes out each month. Zero-Based Budgeting "
                      "gives every bit of income a job, so more can go to savings.",
    "Big Spender": "Very little is left each month. Envelope budgeting sets a fixed "
                   "amount per category, and when it is empty you stop spending.",
    "Overspender": "You spent more than you had. Envelope budgeting puts a hard "
                   "limit on every category so it cannot happen again.",
    "Debt-Heavy": "Debt takes a large share of your money. Zero-Based Budgeting "
                  "plans every bit of income, including your repayments.",
}


def recommend_style(label: str) -> tuple[str | None, str]:
    """Profile label -> (budgeting style, one-sentence reason)."""
    style = STYLE_FOR_LABEL.get(label)
    return style, (STYLE_REASON.get(label, "") if style else "")


def _money(cur: str, x: float) -> str:
    return f"{cur} {x:,.0f}"


def _pct(x: float) -> str:
    return f"{x * 100:.0f}%"


def build_profile(req: ProfileRequest) -> ProfileResponse:
    rules = RULES[req.user_type]
    income, spend, cur = req.monthly_income, req.monthly_expenses, req.currency
    metrics: list[Metric] = []
    tips: list[str] = []
    budget_tips: list[str] = []

    if income <= 0:
        tips.append("Add your monthly income so these tips can be personal to you.")
        return ProfileResponse(
            user_type=req.user_type, label="Getting Started",
            summary="Add your income to see your financial profile.",
            metrics=metrics, tips=tips)

    if req.expense_count is not None and req.expense_count < MIN_EXPENSES:
        tips.append(
            f"Log at least {MIN_EXPENSES} expenses this month so your profile "
            "is fair. It is too early to judge."
        )
        return ProfileResponse(
            user_type=req.user_type, label="Getting Started",
            summary="Not enough spending logged yet this month.",
            metrics=metrics, tips=tips)

    # ----- shared: savings rate against the target for this user type -----
    target = rules["savings_target"]
    rate = req.monthly_savings / income
    gap = target - rate
    status = "good" if gap <= 0 else "watch" if gap <= 0.05 else "risk"
    metrics.append(Metric(key="savings_rate", label="Savings rate",
                          value=round(rate, 3), target=target, status=status))

    if spend > income:
        tips.append(
            f"You spent {_money(cur, spend - income)} more than you earned this "
            "month. Start with your biggest category."
        )

    top = None
    if spend > 0 and req.category_spend:
        name, amount = max(req.category_spend.items(), key=lambda kv: kv[1])
        top = (name, amount, amount / spend)

    if req.user_type is UserType.student:
        _student(req, rate, target, top, metrics, tips, budget_tips)
    else:
        _working_adult(req, rate, target, rules, metrics, tips)

    if not tips:
        tips.append("You are on track this month. Keep it up.")
    label, summary, method = _classify_ai(req, rate, rules)
    style, style_reason = recommend_style(label)
    return ProfileResponse(user_type=req.user_type, label=label, summary=summary,
                           metrics=metrics, tips=tips, budget_tips=budget_tips,
                           recommended_style=style, style_reason=style_reason,
                           method=method)


def _classify_ai(req: ProfileRequest, rate: float, rules: dict) -> tuple[str, str, str]:
    """Label from the K-Means model (same model for Student and Working Adult).
    Any problem -> the old rule-based label, so /profile never breaks."""
    income, spend = req.monthly_income, req.monthly_expenses
    adult = req.user_type is UserType.working_adult
    who = "income" if adult else "allowance"

    features = profile_cluster.make_features(
        income, spend, req.monthly_savings, req.debt_payments, req.category_spend)
    result = profile_cluster.classify(features, who)
    if result is None:
        return (*_classify(req, rate, rules), "rules")

    label, summary = result
    # Keep the old rule: a thin emergency fund holds a working adult back from the top label.
    if (adult and label == "Super Saver" and spend > 0
            and req.emergency_fund is not None
            and req.emergency_fund / spend < rules["emergency_months_min"]):
        label = "Balanced Saver"
        summary = SUMMARY_FALLBACK_THIN_FUND.format(s=round(rate * 100))
    return label, summary, "kmeans"


SUMMARY_FALLBACK_THIN_FUND = (
    "You save {s}% of your income, but your emergency fund is still thin."
)


def _classify(req: ProfileRequest, rate: float, rules: dict) -> tuple[str, str]:
    """Pick the profile label. The same numbers can give a different label for a
    Student and a Working Adult because the savings target is different."""
    target = rules["savings_target"]
    income, spend = req.monthly_income, req.monthly_expenses
    adult = req.user_type is UserType.working_adult
    who = "income" if adult else "allowance"

    if spend > income:
        return "Overspender", f"You spent more than your {who} this month."

    if adult and req.debt_payments / income > rules["debt_share_max"]:
        return "Debt-Heavy", (
            f"Debt payments take {_pct(req.debt_payments / income)} of your income."
        )

    if rate >= target * 1.5:
        label = "Super Saver"
    elif rate >= target:
        label = "Balanced Saver"
    elif rate >= target / 2:
        label = "Steady Spender"
    else:
        label = "Big Spender"

    # A thin emergency fund holds a working adult back from the top label.
    if (adult and label == "Super Saver" and spend > 0
            and req.emergency_fund is not None
            and req.emergency_fund / spend < rules["emergency_months_min"]):
        label = "Balanced Saver"

    role = "working adult" if adult else "student"
    return label, (
        f"You save {_pct(rate)} of your {who}. The target for a {role} "
        f"is {_pct(target)}."
    )


def _student(req, rate, target, top, metrics, tips, budget_tips):
    cur, income = req.currency, req.monthly_income

    # Money left each week after paying yourself first.
    weekly = income * (1 - target) / 4.33
    metrics.append(Metric(key="weekly_spending_room", label="Weekly spending room",
                          value=round(weekly, 2), status="info"))

    if rate < target:
        tips.append(
            f"Aim to move {_money(cur, income * target)} ({_pct(target)}) into savings "
            "the day your allowance arrives, then spend what is left."
        )
    # These two are spending-plan advice, so the app shows them on the Budget screen.
    budget_tips.append(
        f"To stretch your allowance, plan on about {_money(cur, weekly)} a week "
        "for everything else."
    )
    if top and top[2] > 0.40:
        budget_tips.append(
            f"Spending on {top[0]} is {_pct(top[2])} of your total. A weekly cap of "
            f"{_money(cur, top[1] / 4.33 * 0.8)} would trim it by about 20%."
        )


def _working_adult(req, rate, target, rules, metrics, tips):
    cur, income, spend = req.currency, req.monthly_income, req.monthly_expenses

    if rate < target:
        tips.append(
            f"Your savings rate is {_pct(rate)}. Try to reach {_pct(target)} "
            f"({_money(cur, income * target)} a month)."
        )

    # Emergency fund: months of expenses already covered (skipped if not tracked).
    if spend > 0 and req.emergency_fund is not None:
        lo, hi = rules["emergency_months_min"], rules["emergency_months_max"]
        months = req.emergency_fund / spend
        status = "good" if months >= lo else "watch" if months >= 1 else "risk"
        metrics.append(Metric(key="emergency_months", label="Emergency fund (months)",
                              value=round(months, 1), target=lo, status=status))
        if months < lo:
            tips.append(
                f"Your emergency fund covers {months:.1f} months. Build it to at least "
                f"{lo} months of expenses ({_money(cur, spend * lo)}); "
                f"you are {_money(cur, spend * lo - req.emergency_fund)} short."
            )
        elif months > hi:
            tips.append(
                f"You hold more than {hi} months of expenses in reserve. Extra cash "
                "could go toward debt or long-term goals."
            )

    # Debt payments as a share of income.
    share = req.debt_payments / income
    ok, mx = rules["debt_share_comfortable"], rules["debt_share_max"]
    status = "good" if share <= ok else "watch" if share <= mx else "risk"
    metrics.append(Metric(key="debt_share", label="Debt payments / income",
                          value=round(share, 3), target=mx, status=status))
    if share > mx:
        tips.append(
            f"Debt payments take {_pct(share)} of your income, above the usual "
            f"{_pct(mx)} limit. Prioritise paying down the highest-interest debt."
        )
    elif share > ok:
        tips.append(f"Debt payments are {_pct(share)} of income. Keep an eye on it.")


@router.post("/profile", response_model=ProfileResponse)
def profile(req: ProfileRequest) -> ProfileResponse:
    return build_profile(req)