import os, re
from datetime import datetime, timedelta, timezone
from collections import defaultdict
from dotenv import load_dotenv
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
import firebase_admin
from firebase_admin import credentials, firestore

# NEW: role-aware profile (Student / Working Adult)
from financial_profile import router as profile_router, ProfileRequest, build_profile

load_dotenv()

# NEW: a readable message instead of a crash that just says "site can't be reached".
_cred_path = os.getenv("GOOGLE_APPLICATION_CREDENTIALS")
if not _cred_path or not os.path.exists(_cred_path):
    raise SystemExit(
        "\nSERVER NOT STARTED: GOOGLE_APPLICATION_CREDENTIALS is missing or the file "
        f"does not exist.\n  value: {_cred_path!r}\n"
        "Check your .env file (it must be in the folder you run uvicorn from) and "
        "that the path points to your Firebase service-account .json file.\n"
    )

firebase_admin.initialize_app(credentials.Certificate(_cred_path))
db = firestore.client()
app = FastAPI()

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # fine for development; restrict before release
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(profile_router)  # NEW: adds POST /profile

MY_TZ = timezone(timedelta(hours=8))  # Malaysia time


@app.get("/")
def home():
    return {"status": "SmartSpend AI is running"}


# ---------- 1. AUTO-CATEGORIZE ----------
# Every category the app can create (CategoryStore + onboarding). The names must
# match the app exactly. Users can also make their own categories; those are
# learned through /learn instead of keywords.
EXPENSE_CATS = ["Food", "Groceries", "Transport", "Shopping", "Bills",
                "Phone & Data", "Personal Care", "Entertainment", "Health",
                "Education", "Tuition & Fees", "Books & Supplies", "Rent",
                "Insurance", "Loan Repayment", "Tax", "Family Support", "Other"]
INCOME_CATS = ["Salary", "Allowance", "Part-time job", "Scholarship",
               "Study loan", "Freelance", "Bonus", "Business", "Investment",
               "Gift", "Other"]

# A student does not have Rent, an adult does not have Tuition & Fees, and so on.
# When the user lacks the category we matched, try these in order. If none of
# them exist either, the match is skipped and the next category is tried.
FALLBACKS = {
    "Groceries": ["Food"],
    "Tuition & Fees": ["Education"],
    "Books & Supplies": ["Education"],
    "Phone & Data": ["Bills"],
    "Rent": ["Bills"],
    "Insurance": ["Bills"],
    "Loan Repayment": ["Bills"],
    "Tax": ["Bills"],
    # income
    "Bonus": ["Salary"],
    "Part-time job": ["Salary", "Allowance"],
    "Scholarship": ["Allowance"],
    "Study loan": ["Allowance"],
    "Freelance": ["Salary"],
    "Business": ["Salary"],
}

# Order matters: the first category that matches wins, so specific categories
# come before general ones.
KEYWORDS = {
    "Loan Repayment": ["loan", "instalment", "installment", "repayment", "repay",
                       "hutang", "car loan", "housing loan"],
    "Rent": ["rent", "rental", "landlord", "mortgage", "sewa"],
    "Insurance": ["insurance", "takaful", "insurans"],
    "Groceries": ["grocery", "groceries", "supermarket", "mydin", "giant",
                  "aeon", "tesco", "lotus", "99 speedmart", "kk mart",
                  "7 eleven", "7-eleven", "econsave", "market", "pasar", "grocer"],
    "Food": ["starbucks", "mcd", "mcdonald", "kfc", "restaurant", "cafe", "nasi",
             "makan", "grab food", "grabfood", "foodpanda", "pizza", "coffee",
             "lunch", "dinner", "breakfast", "supper", "mamak", "teh", "bubble tea",
             "boba", "tealive", "chicken", "rice", "burger", "snack", "drink",
             "roti", "mee", "laksa", "satay", "kopi", "kopitiam", "zus", "chagee",
             "subway", "dominos", "texas chicken", "secret recipe", "sushi",
             "ramen", "noodle", "noodles", "bakery", "bread", "ice cream",
             "dessert", "juice", "milk tea", "tea"],
    "Transport": ["grab", "petrol", "shell", "petronas", "petron", "caltex", "toll",
                  "lrt", "mrt", "ktm", "erl", "monorail", "parking", "touch n go",
                  "tng", "bus", "taxi", "fuel", "uber", "mycar", "bolt", "indrive",
                  "train", "flight", "airasia", "car wash", "road tax", "saman"],
    "Tax": ["tax", "lhdn", "zakat", "cukai"],
    "Shopping": ["shopee", "lazada", "tiktok shop", "mall", "uniqlo", "zalora",
                 "clothes", "shirt", "shoes", "mr diy", "daiso", "ikea", "h&m",
                 "shein", "bag", "dress", "pants", "gift shop", "gadget",
                 "phone case", "taobao", "aliexpress", "amazon", "ebay",
                 "johor premium outlet", "jpo"],
    "Phone & Data": ["celcom", "maxis", "digi", "u mobile", "umobile", "hotlink",
                     "yes 5g", "data plan", "mobile data", "phone bill",
                     "prepaid", "postpaid", "top up", "topup"],
    "Bills": ["tnb", "unifi", "water bill", "syabas", "air selangor", "electric",
              "electricity", "bill", "reload", "internet", "wifi",
              "subscription", "astro"],
    "Personal Care": ["haircut", "hair cut", "salon", "barber", "shampoo",
                      "skincare", "watsons", "guardian", "toothpaste", "soap",
                      "makeup", "laundry", "dobi", "spa", "massage", "nails",
                      "manicure", "perfume", "lotion", "facial", "razor"],
    "Entertainment": ["netflix", "spotify", "cinema", "tgv", "gsc", "game",
                      "gaming", "steam", "movie", "concert", "youtube", "disney",
                      "karaoke", "bowling", "arcade", "ticket", "tickets",
                      "playstation", "xbox", "genshin", "mobile legends", "hobby"],
    "Health": ["pharmacy", "clinic", "hospital", "doctor", "medicine", "vitamin",
               "dentist", "dental", "checkup", "check up", "supplement", "panadol",
               "mask", "optometrist", "glasses", "contact lens", "physio"],
    "Tuition & Fees": ["tuition", "semester", "fees", "yuran", "exam fee",
                       "registration fee", "course fee"],
    "Books & Supplies": ["book", "books", "textbook", "notebook", "stationery",
                         "supplies", "printing", "print", "photocopy", "pen"],
    "Education": ["course", "exam", "school", "college", "university",
                  "assignment", "workshop", "class", "uniform", "kolej", "fee"],
    "Family Support": ["family support", "parents", "ibu bapa", "duit mak",
                       "remittance"],
}

# Order matters here too.
INCOME_KEYWORDS = {
    "Bonus": ["bonus", "incentive"],
    "Salary": ["salary", "gaji", "payroll"],
    "Part-time job": ["part time", "part-time", "wage", "wages", "shift"],
    "Freelance": ["freelance", "commission", "gig", "side income"],
    "Scholarship": ["scholarship", "biasiswa", "bursary", "stipend", "bantuan"],
    "Study loan": ["study loan", "ptptn"],
    "Allowance": ["allowance", "duit belanja", "pocket money"],
    "Business": ["business", "sales", "client"],
    "Investment": ["dividend", "stock", "stocks"],
    "Gift": ["gift", "angpao", "ang pao", "duit raya", "hongbao", "red packet"],
}

# Income words that are also common in expenses ("gift shop", "business lunch").
# If one of these matches AND an expense keyword matches, it is an expense.
WEAK_INCOME = {"gift", "wage", "wages", "shift", "commission", "bantuan",
               "ptptn", "business", "sales", "client", "stock", "stocks",
               "gig", "part time", "part-time", "incentive"}

# Words that mean money going out, even if an income word is also present
# ("ptptn repayment" is a loan payment, not study-loan income).
REPAY_WORDS = ["repayment", "repay", "instalment", "installment", "bayar"]


def has_word(text: str, word: str) -> bool:
    # whole-word match: "bus" does not match "business"
    return re.search(rf"(?<!\w){re.escape(word)}(?!\w)", text) is not None


def resolve(cat: str, available):
    """Map a matched category to one the user really has.

    available = the user's category names (None = unknown, accept as is).
    Returns the user's own spelling, or None if neither the category nor any
    fallback exists for this user.
    """
    if available is None:
        return cat
    have = {a.strip().lower(): a for a in available}
    for c in [cat] + FALLBACKS.get(cat, []):
        if c.lower() in have:
            return have[c.lower()]
    return None


def has_expense_keyword(text: str) -> bool:
    t = text.lower()
    return any(has_word(t, w) for words in KEYWORDS.values() for w in words)


def categorize_text(text: str, available=None):
    t = text.lower()
    for cat, words in KEYWORDS.items():
        if any(has_word(t, w) for w in words):
            found = resolve(cat, available)
            if found:
                return found
    return None


def detect_type(text: str, expense_names=None, income_names=None):
    t = text.lower()
    if not any(has_word(t, w) for w in REPAY_WORDS):
        for cat, words in INCOME_KEYWORDS.items():
            hit = next((w for w in words if has_word(t, w)), None)
            if hit is None:
                continue
            if hit in WEAK_INCOME and has_expense_keyword(text):
                break  # e.g. "gift shop": the expense reading wins
            return "income", resolve(cat, income_names)
    return "expense", categorize_text(text, expense_names)


def parse_expense(text: str):
    m = re.search(r"(?:rm\s*)?(\d+(?:[.,]\d{1,2})?)", text, re.IGNORECASE)
    amount = float(m.group(1).replace(",", ".")) if m else None
    title = re.sub(r"(?:rm\s*)?\d+(?:[.,]\d{1,2})?", "", text, flags=re.IGNORECASE).strip()
    return title or text, amount


# ---------- learning from the user's own choices ----------
def memory_key(title: str) -> str:
    t = re.sub(r"[^a-z0-9 ]", "", title.lower())
    t = re.sub(r"\s+", " ", t).strip()
    return t.replace(" ", "_")[:100]


def memory_ref(user_id: str, title: str):
    key = memory_key(title)
    if not key:
        return None
    return (db.collection("users").document(user_id)
              .collection("categoryMemory").document(key))


def recall(user_id: str, title: str):
    ref = memory_ref(user_id, title)
    if ref is None:
        return None
    snap = ref.get()
    return snap.to_dict() if snap.exists else None


class ExpenseText(BaseModel):
    text: str
    user_id: str | None = None
    # NEW (optional): the category names this user has right now. Send
    # CategoryStore.instance.names(true) / names(false). Without them the
    # server answers from the full lists above, like before.
    expense_categories: list[str] | None = None
    income_categories: list[str] | None = None


class LearnRequest(BaseModel):
    user_id: str
    title: str
    category: str
    type: str = "expense"


@app.post("/categorize")
def categorize(req: ExpenseText):
    title, amount = parse_expense(req.text)

    # 1) the user's own earlier choice wins
    if req.user_id:
        try:
            mem = recall(req.user_id, title)
        except Exception:
            mem = None
        if mem:
            mem_type = mem.get("type", "expense")
            have = req.income_categories if mem_type == "income" else req.expense_categories
            mem_cat = mem.get("category")
            # Ignore a remembered category the user has since renamed or deleted.
            if have is None or (mem_cat or "").strip().lower() in {h.strip().lower() for h in have}:
                return {"title": title, "amount": amount,
                        "category": mem_cat, "type": mem_type,
                        "source": "memory"}

    # 2) keyword lists (only categories this user has, with fallbacks)
    tx_type, category = detect_type(req.text, req.expense_categories,
                                    req.income_categories)
    return {"title": title, "amount": amount, "category": category,
            "type": tx_type, "source": "keywords" if category else "unknown"}


@app.post("/learn")
def learn(req: LearnRequest):
    category = req.category.strip()
    if not category or len(category) > 50:
        return {"saved": False, "reason": "invalid category"}
    ref = memory_ref(req.user_id, req.title)
    if ref is None:
        return {"saved": False, "reason": "empty title"}
    ref.set({"category": category, "type": req.type,
             "title": req.title.strip(),
             "updatedAt": firestore.SERVER_TIMESTAMP})
    return {"saved": True}


# ---------- 2. CHAT (analyzes the user's data) ----------
def to_dt(v):
    if isinstance(v, datetime):
        v = v if v.tzinfo else v.replace(tzinfo=timezone.utc)
        return v.astimezone(MY_TZ)
    if isinstance(v, str):
        try:
            d = datetime.fromisoformat(v.replace("Z", "+00:00"))
            d = d if d.tzinfo else d.replace(tzinfo=MY_TZ)
            return d.astimezone(MY_TZ)
        except ValueError:
            return None
    return None


def is_income(e: dict) -> bool:
    t = e.get("type")
    if isinstance(t, str):
        return "income" in t.lower()      # "income", "TxType.income", "Income"
    if isinstance(t, bool):
        return False
    if isinstance(t, int):
        return t == 0                     # enum order: income = 0, expense = 1
    return False


def load_transactions(user_id: str):
    docs = db.collection("users").document(user_id).collection("transactions").stream()
    out = []
    for d in docs:
        e = d.to_dict()
        e["_dt"] = to_dt(e.get("date"))
        e["_income"] = is_income(e)
        e["title"] = e.get("title") or e.get("notes") or e.get("category") or ""
        e["category"] = e.get("category") or "Other"
        try:
            e["amount"] = float(e.get("amount", 0))
        except (TypeError, ValueError):
            e["amount"] = 0.0
        out.append(e)
    return out


def period_range(q: str):
    now = datetime.now(MY_TZ)
    start_today = now.replace(hour=0, minute=0, second=0, microsecond=0)
    first_this_month = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    if "today" in q:
        return start_today, now, "today"
    if "week" in q:
        return now - timedelta(days=7), now, "in the last 7 days"
    if "last month" in q:
        prev_start = (first_this_month - timedelta(days=1)).replace(day=1)
        return prev_start, first_this_month, "last month"
    if "month" in q:
        return first_this_month, now, "this month"
    return None, None, "overall"


class ChatRequest(BaseModel):
    user_id: str
    message: str
    user_type: str = "Student"  # NEW: 'Student' or 'Working Adult'


HELP = ("I can answer things like:\n"
        "• How much did I spend this month?\n"
        "• What's my biggest category?\n"
        "• How much on food last month?\n"
        "• Show my breakdown this week\n"
        "• What's my income this month?\n"
        "• What's my balance this month?\n"
        "• Give me some advice")

# NEW: questions that should get advice judged for the user's type.
ADVICE_WORDS = ["advice", "tip", "tips", "suggest", "suggestion", "recommend", "profile"]
ADVICE_PHRASES = ["should i save", "how am i doing", "on track", "financial profile"]
# Must match kDebtCategory in the app (compared in lower case).
DEBT_CATEGORY = "loan repayment"

# Extra ways to ask for a category in chat, e.g. "how much on tuition".
# "A & B" names are also split automatically into "a" and "b".
CATEGORY_ALIASES = {
    "groceries": ["grocery"],
    "bills": ["bill"],
    "transport": ["transportation"],
    "tuition & fees": ["fee"],
    "books & supplies": ["book"],
    "loan repayment": ["loan", "repayment"],
    "family support": ["family"],
    "rent": ["rental"],
    "health": ["medical"],
}


def category_aliases(name: str) -> set:
    n = name.strip().lower()
    out = {n}
    for part in re.split(r"\s*(?:&|/|\band\b)\s*", n):
        if len(part) >= 3:
            out.add(part)
    out.update(CATEGORY_ALIASES.get(n, []))
    return out


def find_category_in_question(q: str, names):
    """Category named in the question; the longest matching alias wins."""
    best, best_len = None, 0
    for cat in names:
        for alias in category_aliases(cat):
            if len(alias) > best_len and has_word(q, alias):
                best, best_len = cat, len(alias)
    return best


def advice_reply(user_type: str, transactions: list) -> str:
    """This month's numbers -> tips for a Student or a Working Adult."""
    now = datetime.now(MY_TZ)
    first = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    month = [e for e in transactions if e["_dt"] and first <= e["_dt"] <= now]

    income = sum(e["amount"] for e in month if e["_income"])
    spent = [e for e in month if not e["_income"]]
    expenses = sum(e["amount"] for e in spent)
    debt = sum(e["amount"] for e in spent
               if e["category"].strip().lower() == DEBT_CATEGORY)
    by_category = defaultdict(float)
    for e in spent:
        by_category[e["category"]] += e["amount"]

    profile = build_profile(ProfileRequest(
        user_type=user_type,
        currency="RM",
        monthly_income=income,
        monthly_expenses=expenses,
        monthly_savings=max(income - expenses, 0),
        debt_payments=debt,
        category_spend=dict(by_category),
        expense_count=len(spent),
    ))
    lines = "\n".join(f"• {t}" for t in profile.tips)
    return f"Tips for a {profile.user_type.value.lower()} (this month):\n{lines}"


@app.post("/chat")
def chat(req: ChatRequest):
    q = req.message.lower()
    start, end, label = period_range(q)
    all_tx = load_transactions(req.user_id)
    everything = all_tx  # NEW: unfiltered copy, advice always uses this month

    # NEW: advice judged by user type
    if any(has_word(q, w) for w in ADVICE_WORDS) or any(p in q for p in ADVICE_PHRASES):
        return {"reply": advice_reply(req.user_type, everything)}

    if start:
        all_tx = [e for e in all_tx if e["_dt"] and start <= e["_dt"] <= end]

    incomes = [e for e in all_tx if e["_income"]]
    expenses = [e for e in all_tx if not e["_income"]]
    total_in = sum(e["amount"] for e in incomes)

    # Income questions
    if any(has_word(q, w) for w in ["income", "earn", "earned", "salary"]):
        return {"reply": f"Your income {label} is RM{total_in:.2f} across {len(incomes)} entries."}

    # Balance (works even when there are no expenses)
    if any(has_word(q, w) for w in ["balance", "left", "saving", "savings"]):
        total_out = sum(e["amount"] for e in expenses)
        return {"reply": f"{label.capitalize()}: income RM{total_in:.2f}, "
                         f"expenses RM{total_out:.2f}, left RM{total_in - total_out:.2f}."}

    if not expenses:
        return {"reply": f"I couldn't find any expenses {label}."}

    totals = defaultdict(float)
    for e in expenses:
        totals[e["category"]] += e["amount"]
    grand = sum(totals.values()) or 1

    # A specific category, e.g. "how much on food" or "how much on tuition"
    cat = find_category_in_question(q, totals)
    if cat:
        amt = totals[cat]
        return {"reply": f"You spent RM{amt:.2f} on {cat} {label} ({amt/grand:.0%} of your spending)."}

    # Biggest category
    if any(has_word(q, w) for w in ["most", "biggest", "highest", "top"]):
        cat, amt = max(totals.items(), key=lambda x: x[1])
        return {"reply": f"Your biggest category {label} is {cat}: RM{amt:.2f} ({amt/grand:.0%})."}

    # Single largest expense
    if "expensive" in q or "largest" in q:
        e = max(expenses, key=lambda x: x["amount"])
        return {"reply": f"Your largest expense {label} was {e['title']} at RM{e['amount']:.2f}."}

    # Breakdown
    if any(w in q for w in ["breakdown", "summary", "category", "categories"]):
        lines = [f"{c}: RM{a:.2f}" for c, a in sorted(totals.items(), key=lambda x: -x[1])]
        return {"reply": f"Spending {label}:\n" + "\n".join(lines) + f"\nTotal: RM{grand:.2f}"}

    # Total
    if any(w in q for w in ["total", "how much", "spent", "spend"]):
        return {"reply": f"You spent RM{grand:.2f} {label} across {len(expenses)} expenses."}

    return {"reply": HELP}
