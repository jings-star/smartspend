import '../models/tax_relief.dart';
import '../models/transaction_item.dart';


class TaxRules {
  TaxRules._();

  static int get currentYear => DateTime.now().year;

  // ----------------------------------------------------------------
  // THE RELIEFS
  // ----------------------------------------------------------------

  /// Given to every resident taxpayer automatically.
  static const double individualRelief = 9000;

  static const lifestyle = TaxReliefType(
    id: 'lifestyle',
    name: 'Lifestyle relief',
    emoji: '💻',
    cap: 2500,
    hint: 'Books, smartphone, tablet, computer, internet bill, '
        'skills courses. Keep the receipt.',
  );
  static const sports = TaxReliefType(
    id: 'sports',
    name: 'Sports relief',
    emoji: '🏸',
    cap: 1000,
    hint: 'Sports equipment, gym membership, sports facility and '
        'competition fees. Separate from lifestyle relief.',
  );
  static const education = TaxReliefType(
    id: 'education',
    name: 'Education fees',
    emoji: '🎓',
    cap: 7000,
    hint: 'Recognised institution in Malaysia (diploma, degree, '
        'postgraduate). Skills courses are limited to RM2,000.',
  );
  static const medical = TaxReliefType(
    id: 'medical',
    name: 'Medical expenses',
    emoji: '🩺',
    cap: 10000,
    hint: 'Serious illness treatment, fertility, vaccination, dental, '
        'full medical check-up (check-up, vaccination, dental: RM1,000 each). '
        'Normal GP visits and medicine do not qualify.',
  );
  static const parentsMedical = TaxReliefType(
    id: 'parents_medical',
    name: 'Medical care for parents',
    emoji: '👪',
    cap: 8000,
    hint: 'Medical, dental, special-needs or nursing-home care for parents '
        'or grandparents. Needs a medical practitioner certification.',
  );
  static const lifeInsurance = TaxReliefType(
    id: 'life_insurance',
    name: 'Life insurance / takaful',
    emoji: '🛡️',
    cap: 3000,
    hint: 'Life insurance or family takaful premiums. EPF is a separate '
        'RM4,000 relief.',
  );
  static const medInsurance = TaxReliefType(
    id: 'med_insurance',
    name: 'Education & medical insurance',
    emoji: '🏥',
    cap: 4000,
    hint: 'Medical card or education insurance premiums for you, '
        'your spouse or your children.',
  );
  static const epf = TaxReliefType(
    id: 'epf',
    name: 'EPF contribution',
    emoji: '🏦',
    cap: 4000,
    hint: 'Your own EPF contribution (mandatory or voluntary).',
  );
  static const prs = TaxReliefType(
    id: 'prs',
    name: 'PRS / deferred annuity',
    emoji: '🌱',
    cap: 3000,
    hint: 'Contributions to an approved Private Retirement Scheme.',
  );
  static const sspn = TaxReliefType(
    id: 'sspn',
    name: 'SSPN savings',
    emoji: '📘',
    cap: 8000,
    hint: 'Net deposits (deposits minus withdrawals) into your '
        "child's SSPN account this year.",
  );
  static const socso = TaxReliefType(
    id: 'socso',
    name: 'SOCSO / EIS',
    emoji: '🧾',
    cap: 350,
    hint: 'Your own SOCSO and Employment Insurance contributions.',
  );
  static const childcare = TaxReliefType(
    id: 'childcare',
    name: 'Childcare fees',
    emoji: '🧒',
    cap: 3000,
    hint: 'Fees to a registered childcare centre or kindergarten.',
  );
  static const ev = TaxReliefType(
    id: 'ev',
    name: 'EV charging / composting',
    emoji: '🔌',
    cap: 2500,
    hint: 'EV charging equipment or subscription, or a household '
        'food-waste composting machine.',
  );
  static const tourism = TaxReliefType(
    id: 'tourism',
    name: 'Domestic tourism',
    emoji: '🏝️',
    cap: 1000,
    onlyYears: {2026},
    hint: 'Visit Malaysia Year 2026 only: registered accommodation and '
        'attractions in Malaysia. Keep the receipt.',
  );
  static const zakat = TaxReliefType(
    id: 'zakat',
    name: 'Zakat / fitrah (rebate)',
    emoji: '🕌',
    isRebate: true,
    hint: 'Paid to an authorised zakat body. A rebate: it reduces your '
        'tax RM for RM, not your income.',
  );

  static const all = <TaxReliefType>[
    lifestyle,
    sports,
    education,
    medical,
    parentsMedical,
    lifeInsurance,
    medInsurance,
    epf,
    prs,
    sspn,
    socso,
    childcare,
    ev,
    tourism,
    zakat,
  ];

  static TaxReliefType? byId(String id) {
    for (final r in all) {
      if (r.id == id) return r;
    }
    return null;
  }

  // ----------------------------------------------------------------
  // ELIGIBILITY CHECK  (step 2 of the flow)
  // Looks at: category, note words, and the tax year.
  // ----------------------------------------------------------------

  static final Map<String, List<String>> _keywords = {
    'lifestyle': [
      'laptop', 'macbook', 'computer', 'monitor', 'tablet', 'ipad',
      'smartphone', 'iphone', 'handphone', 'book', 'journal', 'magazine',
      'newspaper', 'internet', 'wifi', 'broadband', 'unifi',
    ],
    'sports': [
      'gym', 'fitness', 'badminton', 'racket', 'racquet', 'futsal', 'yoga',
      'swimming', 'sports', 'running shoes', 'treadmill', 'dumbbell',
      'marathon', 'golf', 'tennis', 'bicycle', 'pilates', 'climbing',
    ],
    'education': [
      'tuition', 'course', 'diploma', 'degree', 'masters', 'phd', 'semester',
      'university', 'college', 'upskill', 'certification',
    ],
    'medical': [
      'check-up', 'checkup', 'medical check', 'health screening', 'vaccine',
      'vaccination', 'dental', 'dentist', 'surgery', 'cancer', 'dialysis',
      'fertility', 'specialist', 'hospital', 'mammogram', 'covid test',
      'mental health', 'counselling', 'psychiatrist',
    ],
    'life_insurance': [
      'life insurance', 'life takaful', 'family takaful', 'whole life',
      'term life',
    ],
    'med_insurance': [
      'medical insurance', 'medical card', 'med card', 'health insurance',
      'education insurance', 'medical takaful', 'hospitalisation',
    ],
    'epf': ['epf', 'kwsp'],
    'prs': ['prs', 'private retirement', 'annuity'],
    'sspn': ['sspn', 'simpanan pendidikan'],
    'socso': ['socso', 'perkeso', 'eis'],
    'childcare': [
      'childcare', 'kindergarten', 'tadika', 'nursery', 'taska', 'daycare',
      'preschool',
    ],
    'ev': ['ev charging', 'ev charger', 'charging station', 'compost'],
    'tourism': [
      'hotel', 'homestay', 'resort', 'chalet', 'theme park', 'tour package',
      'attraction',
    ],
    'zakat': ['zakat', 'fitrah'],
  };

  static final _parentWords = RegExp(
    r'\b(parent|parents|mother|father|mum|mom|dad|ayah|mak|ibu|bapa|'
    r'grandparent|grandma|grandpa|nursing home)\b',
  );

  static final Map<String, RegExp> _regex = {
    for (final e in _keywords.entries)
      e.key: RegExp(
        '\\b(${e.value.map(RegExp.escape).join('|')})s?\\b',
        caseSensitive: false,
      ),
  };

  static bool _has(String id, String text) => _regex[id]!.hasMatch(text);

  /// The reliefs this transaction MAY qualify for, best match first.
  /// Empty list = nothing to suggest (no prompt is shown).
  ///
  /// Only expenses are checked, and only for the tax year of the date.
  static List<TaxReliefType> suggest(TransactionItem t) {
    if (t.type != TxType.expense) return const [];

    final cat = t.category.toLowerCase();
    final text = '${t.title} ${t.splitTitle ?? ''} $cat'.toLowerCase();
    final found = <TaxReliefType>[];

    void add(TaxReliefType r) {
      if (!found.contains(r)) found.add(r);
    }

    // Parents' medical first: "mum dental" must not fall into plain medical.
    final isMedicalText = _has('medical', text) || cat == 'health';
    if (isMedicalText && _parentWords.hasMatch(text)) add(parentsMedical);

    if (_has('zakat', text)) add(zakat);
    if (_has('medical', text)) add(medical);
    if (_has('med_insurance', text)) add(medInsurance);
    if (_has('life_insurance', text)) add(lifeInsurance);
    if (_has('education', text) ||
        cat == 'education' ||
        cat == 'tuition & fees') {
      add(education);
    }
    if (_has('sports', text)) add(sports);
    if (_has('lifestyle', text)) add(lifestyle);
    if (_has('childcare', text)) add(childcare);
    if (_has('epf', text)) add(epf);
    if (_has('prs', text)) add(prs);
    if (_has('sspn', text)) add(sspn);
    if (_has('socso', text)) add(socso);
    if (_has('ev', text)) add(ev);
    if (_has('tourism', text)) add(tourism);

    // "Insurance" with no clue which kind: offer both and let the user pick.
    if (cat == 'insurance' && found.isEmpty) {
      add(lifeInsurance);
      add(medInsurance);
    }

    // Tax-year condition (e.g. tourism relief only exists for YA 2026).
    return found.where((r) => r.validIn(t.date.year)).toList();
  }

  // ----------------------------------------------------------------
  // THE TAX CALCULATOR
  // ----------------------------------------------------------------

  /// Resident individual rates: (upper limit of the band, rate).
  static const _bands = <(double, double)>[
    (5000, 0.00),
    (20000, 0.01),
    (35000, 0.03),
    (50000, 0.06),
    (70000, 0.11),
    (100000, 0.19),
    (400000, 0.25),
    (600000, 0.26),
    (2000000, 0.28),
    (double.infinity, 0.30),
  ];

  /// Rebate for a resident whose chargeable income is RM35,000 or less.
  static const double lowIncomeRebate = 400;
  static const double lowIncomeLimit = 35000;

  /// Tax on [chargeableIncome], before any rebate.
  static double taxOn(double chargeableIncome) {
    var lower = 0.0;
    var tax = 0.0;
    for (final (upper, rate) in _bands) {
      if (chargeableIncome <= lower) break;
      final top = chargeableIncome < upper ? chargeableIncome : upper;
      tax += (top - lower) * rate;
      lower = upper;
    }
    return tax;
  }

  /// The band the income falls in, e.g. 0.11 for RM65,000.
  static double marginalRate(double chargeableIncome) {
    for (final (upper, rate) in _bands) {
      if (chargeableIncome <= upper) return rate;
    }
    return 0.30;
  }

  /// Works out everything the calculator screen shows.
  static TaxResult calculate({
    required double income,
    required Map<String, double> claimedByRelief, // reliefId -> RM recorded
    required double taxPaid,
    required int year,
  }) {
    // Relief claims, each capped at its own yearly limit.
    final claimed = <String, double>{};
    var reliefTotal = individualRelief;
    var rebateTotal = 0.0;
    for (final r in all) {
      if (!r.validIn(year)) continue;
      final raw = claimedByRelief[r.id] ?? 0;
      if (raw <= 0) continue;
      final allowed = r.cap == null ? raw : (raw < r.cap! ? raw : r.cap!);
      claimed[r.id] = allowed;
      if (r.isRebate) {
        rebateTotal += allowed;
      } else {
        reliefTotal += allowed;
      }
    }

    final chargeable = (income - reliefTotal).clamp(0, double.infinity).toDouble();
    final grossTax = taxOn(chargeable);
    final lowRebate =
        (chargeable > 0 && chargeable <= lowIncomeLimit) ? lowIncomeRebate : 0.0;
    final payable = (grossTax - lowRebate - rebateTotal)
        .clamp(0, double.infinity)
        .toDouble();

    // How much tax the recorded reliefs saved (compared with claiming none).
    final noClaimChargeable =
        (income - individualRelief).clamp(0, double.infinity).toDouble();
    final noClaimTax = (taxOn(noClaimChargeable) -
            (noClaimChargeable > 0 && noClaimChargeable <= lowIncomeLimit
                ? lowIncomeRebate
                : 0))
        .clamp(0, double.infinity)
        .toDouble();

    return TaxResult(
      income: income,
      reliefTotal: reliefTotal,
      claimed: claimed,
      chargeableIncome: chargeable,
      grossTax: grossTax,
      rebates: lowRebate + rebateTotal,
      taxPayable: payable,
      taxPaid: taxPaid,
      balance: payable - taxPaid,
      taxSaved: noClaimTax - payable,
      marginalRate: marginalRate(chargeable),
    );
  }
}

class TaxResult {
  final double income;
  final double reliefTotal; // includes the RM9,000 individual relief
  final Map<String, double> claimed; // reliefId -> RM counted (after cap)
  final double chargeableIncome;
  final double grossTax;
  final double rebates;
  final double taxPayable;
  final double taxPaid;

  /// taxPayable - taxPaid. Negative = a refund is expected.
  final double balance;

  /// Tax saved thanks to the reliefs the user recorded.
  final double taxSaved;
  final double marginalRate;

  const TaxResult({
    required this.income,
    required this.reliefTotal,
    required this.claimed,
    required this.chargeableIncome,
    required this.grossTax,
    required this.rebates,
    required this.taxPayable,
    required this.taxPaid,
    required this.balance,
    required this.taxSaved,
    required this.marginalRate,
  });
}
