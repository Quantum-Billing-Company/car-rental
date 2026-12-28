import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'db.dart';
import 'device.dart';
import 'strings.dart';

enum TaxMode { none, inclusive, exclusive }

/// App-wide settings, kept in the database and exposed as a [ChangeNotifier].
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState i = AppState._();

  Map<String, String> _s = {};

  String get lang => _s['lang'] ?? 'ar';
  Locale get locale => Locale(lang);
  bool get rtl => S.rtl.contains(lang);
  String get currency => _s['currency'] ?? (lang == 'ar' ? 'ر.س' : 'SAR');
  int get decimals => int.tryParse(_s['decimals'] ?? '') ?? 2;
  double get taxRate => double.tryParse(_s['tax_rate'] ?? '') ?? 0;
  TaxMode get taxMode => TaxMode.values.firstWhere((m) => m.name == _s['tax_mode'], orElse: () => TaxMode.none);
  String get storeName => _s['store_name'] ?? '';
  String get storePhone => _s['store_phone'] ?? '';
  String get storeAddress => _s['store_address'] ?? '';
  String get taxNumber => _s['tax_number'] ?? '';
  String get receiptFooter => _s['receipt_footer'] ?? '';
  String get paperSize => _s['paper'] ?? '80';
  bool get autoPrint => _s['auto_print'] == '1';
  bool get allowNegativeStock => (_s['neg_stock'] ?? '1') == '1';
  bool get onboarded => _s['onboarded'] == '1';

  /// ISO country code of the store; enables local tax features (SA, EG).
  String get country => _s['country'] ?? '';

  /// Saudi stores with a VAT number print the ZATCA Phase 1 QR code.
  bool get zatcaEnabled => country == 'SA' && taxNumber.isNotEmpty;

  /// Beeps when an item is added or a barcode is found.
  bool get soundOn => (_s['sound'] ?? '1') == '1';

  /// Service charge in percent of the invoice after discount (0 = none).
  double get servicePct => double.tryParse(_s['service_pct'] ?? '') ?? 0;

  /// The store logo printed on receipts, as base64 image bytes ('' = none).
  String get logo => _s['logo'] ?? '';

  /// Saudi e-invoicing Phase 2: set once the device is onboarded with ZATCA.
  bool get zatcaPhase2 => country == 'SA' && (_s['zatca_env'] ?? '').isNotEmpty;
  String get zatcaEnv => _s['zatca_env'] ?? '';
  bool get zatcaAutoSend => _s['zatca_auto'] == '1';

  /// Deliveries and staff are always on for a rental company.
  bool get bookingsOn => true;

  /// Several staff members (choose who makes each contract), or one person
  /// running the company (nothing asks for staff).
  bool get multiStaff => _s['multi_staff'] == '1';

  /// The main staff member: makes contracts when nobody chooses.
  int? get mainStaffId => int.tryParse(_s['main_staff_id'] ?? '');

  /// The company's name in the other language, printed under the name.
  String get storeNameAlt => _s['store_name_alt'] ?? '';

  /// Language of printouts ('' = the app's).
  String get printLang {
    final v = _s['print_lang'] ?? '';
    return S.langs.contains(v) ? v : lang;
  }

  /// Length of a delivery or collection trip, in minutes.
  int get defaultDuration => (double.tryParse(_s['booking_minutes'] ?? '') ?? 60).round().clamp(5, 720).toInt();

  /// Free hours after the last full rental day before late hours count.
  int get graceHours => (int.tryParse(_s['grace_hours'] ?? '') ?? 1).clamp(0, 23);

  /// From this many hours late, a whole extra day is charged instead of hours.
  int get fullDayHours => (int.tryParse(_s['full_day_hours'] ?? '') ?? 4).clamp(1, 24);

  /// The price of a late hour, in percent of the daily price.
  double get hourlyPct => double.tryParse(_s['hourly_pct'] ?? '') ?? 25;

  /// The price of a litre of fuel missing on return.
  double get fuelPrice => double.tryParse(_s['fuel_price'] ?? '') ?? 2.33;

  /// The youngest age a renter may be.
  int get minAge => int.tryParse(_s['min_age'] ?? '') ?? 21;

  /// The default rental length for a new contract, in days.
  int get defaultDays => (int.tryParse(_s['default_days'] ?? '') ?? 1).clamp(1, 365);

  /// The company's branches, one per line ('' = one location).
  List<String> get branches =>
      [for (final b in (_s['branches'] ?? '').split('\n')) if (b.trim().isNotEmpty) b.trim()];

  /// The terms printed on the rental agreement ('' = the built-in ones).
  String get contractTerms => _s['contract_terms'] ?? '';

  /// Kilometres and months between services of a fleet car (0 = not asked).
  int get serviceKm => int.tryParse(_s['service_km'] ?? '') ?? 10000;
  int get serviceMonths => int.tryParse(_s['service_months'] ?? '') ?? 6;

  /// Days before a paper (insurance, registration, inspection) expires to warn.
  int get expiryWarnDays => int.tryParse(_s['expiry_days'] ?? '') ?? 30;

  /// A network receipt printer (ESC/POS on port 9100) that prints directly,
  /// without the system print dialog; '' = use the system printer.
  String get printerHost => _s['printer_host'] ?? '';
  int get printerPort => int.tryParse(_s['printer_port'] ?? '') ?? 9100;

  /// Receipt copies printed for each new invoice (the customer's and the shop's).
  int get printCopies => (int.tryParse(_s['print_copies'] ?? '') ?? 1).clamp(1, 3);

  /// Largest discount a cashier may give, in percent of the invoice (100 = no limit).
  double get maxDiscountPct => double.tryParse(_s['max_discount'] ?? '') ?? 100;

  Future<void> load() async {
    _s = await Db.settings();
    // This device's own printer, paper and language override the shop's.
    for (final k in Device.keys) {
      if (Device.has(k)) _s[k] = Device.get(k);
    }
    if (!_s.containsKey('lang')) {
      // First run: follow the phone's language when we have it.
      final device = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
      if (S.langs.contains(device)) _s['lang'] = device;
    }
    Intl.defaultLocale = lang;
    notifyListeners();
  }

  Future<void> set(String key, String value) async {
    // On a device connected to the shop's server, its printer, paper and
    // language stay its own; everything else is the shop's.
    if (Device.keys.contains(key) && Db.remote) {
      await Device.set(key, value);
    } else {
      await Db.setSetting(key, value);
      if (Device.keys.contains(key) && Device.has(key)) await Device.remove(key);
    }
    _s[key] = value;
    if (key == 'lang') Intl.defaultLocale = value;
    notifyListeners();
  }

  /// Raw setting value, or [fallback] when unset.
  String get(String key, [String fallback = '']) => _s[key] ?? fallback;

  String t(String key) => S.t(lang, key);

  /// [key] in [language], for printouts in another language than the app's.
  String tIn(String language, String key) => S.t(language, key);

  String money(num v) {
    final f = NumberFormat.decimalPatternDigits(locale: 'en', decimalDigits: decimals);
    final n = f.format(v);
    return rtl ? '$n $currency' : '$currency $n';
  }

  String number(num v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return NumberFormat('0.###', 'en').format(v);
  }

  String date(DateTime d) => DateFormat('yyyy/MM/dd', 'en').format(d);
  String dateTime(DateTime d) => DateFormat('yyyy/MM/dd  HH:mm', 'en').format(d);

  /// Splits a cart [gross] (after discount) into (tax, total) for the tax mode.
  (double, double) applyTax(double gross) {
    switch (taxMode) {
      case TaxMode.none:
        return (0, r2(gross));
      case TaxMode.inclusive:
        final tax = r2(gross * taxRate / (100 + taxRate));
        return (tax, r2(gross));
      case TaxMode.exclusive:
        final tax = r2(gross * taxRate / 100);
        return (tax, r2(gross + tax));
    }
  }
}

final app = AppState.i;
String tr(String key) => app.t(key);
