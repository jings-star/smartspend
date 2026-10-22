import 'package:intl/intl.dart';

import 'preferences_store.dart';

/// Everything the app needs to know about one currency.
class CurrencyInfo {
  final String code; // MYR
  final String name; // Malaysian Ringgit
  final String symbol; // RM
  final String country; // 2-letter country code, used for the flag (MY)

  const CurrencyInfo(this.code, this.name, this.symbol, this.country);

  /// Emoji flag built from the country code, e.g. "MY" -> 🇲🇾
  String get flag => String.fromCharCodes(
        country.toUpperCase().codeUnits.map((c) => 0x1F1E6 + c - 0x41),
      );

  /// Japanese yen etc. have no decimals.
  int get decimals => (code == 'JPY' || code == 'KRW' || code == 'IDR') ? 0 : 2;
}

/// The list shown in the currency sheet. Add a new line to add a currency.
const kCurrencies = <CurrencyInfo>[
  CurrencyInfo('MYR', 'Malaysian Ringgit', 'RM', 'MY'),
  CurrencyInfo('USD', 'US Dollar', r'$', 'US'),
  CurrencyInfo('SGD', 'Singapore Dollar', r'$', 'SG'),
  CurrencyInfo('JPY', 'Japanese Yen', '¥', 'JP'),
  CurrencyInfo('EUR', 'Euro', '€', 'EU'),
  CurrencyInfo('GBP', 'British Pound', '£', 'GB'),
  CurrencyInfo('CNY', 'Chinese Yuan', 'CN¥', 'CN'),
  CurrencyInfo('AUD', 'Australian Dollar', r'A$', 'AU'),
  CurrencyInfo('THB', 'Thai Baht', '฿', 'TH'),
  CurrencyInfo('IDR', 'Indonesian Rupiah', 'Rp', 'ID'),
  CurrencyInfo('KRW', 'South Korean Won', '₩', 'KR'),
  CurrencyInfo('INR', 'Indian Rupee', '₹', 'IN'),
];

/// Finds a currency by its code (falls back to the first one).
CurrencyInfo currencyOf(String code) => kCurrencies.firstWhere(
      (c) => c.code == code,
      orElse: () => kCurrencies.first,
    );

/// Use this everywhere an amount is shown:
///   Money.format(17)  ->  "RM 17.00"  (or "$ 17.00" etc.)
///
/// It only changes the symbol/format. It does NOT convert the value.
class Money {
  /// Symbol of the selected currency, e.g. "RM" or "$".
  static String get symbol =>
      currencyOf(PreferencesStore.currency.value).symbol;

  static String format(num amount, {String? code}) {
    final c = currencyOf(code ?? PreferencesStore.currency.value);
    return NumberFormat.currency(
      symbol: '${c.symbol} ',
      decimalDigits: c.decimals,
    ).format(amount);
  }
}