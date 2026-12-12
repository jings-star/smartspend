import 'package:intl/intl.dart';

import 'preferences_store.dart';

/// Everything the app needs to know about one currency.
class CurrencyInfo {
  final String code;
  final String name;
  final String symbol;
  final String country;

  const CurrencyInfo(this.code, this.name, this.symbol, this.country);

  String get flag => String.fromCharCodes(
        country.toUpperCase().codeUnits.map((c) => 0x1F1E6 + c - 0x41),
      );

  int get decimals => (code == 'JPY' || code == 'KRW' || code == 'IDR') ? 0 : 2;
}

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

CurrencyInfo currencyOf(String code) => kCurrencies.firstWhere(
      (c) => c.code == code,
      orElse: () => kCurrencies.first,
    );


class Money {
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