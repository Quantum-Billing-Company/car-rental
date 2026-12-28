import 'app_state.dart';
import 'db.dart';
import 'models.dart';

/// A rental company's usual extras and fees, in the app's language: extras
/// charged per day, fees charged once, and a few supplies kept in stock.
/// Prices are a starting point in Saudi riyals.
Future<void> addSamplePriceList() async {
  final ar = app.rtl;
  String s(String en, String a) => ar ? a : en;
  final insurance = s('Insurance', 'التأمين');
  final equipment = s('Equipment', 'التجهيزات');
  final drivers = s('Drivers', 'السائقون');
  final services = s('Services', 'الخدمات');
  final supplies = s('Supplies', 'المستلزمات');

  // Extras by the day: (name, category, price per day)
  final daily = [
    (s('Full insurance (zero excess)', 'تأمين شامل بدون تحمل'), insurance, 45.0),
    (s('Collision damage waiver (CDW)', 'إعفاء من أضرار التصادم'), insurance, 25.0),
    (s('Extra driver', 'سائق إضافي'), drivers, 20.0),
    (s('Child seat', 'كرسي أطفال'), equipment, 15.0),
    (s('GPS navigation', 'جهاز ملاحة GPS'), equipment, 10.0),
    (s('Unlimited kilometres', 'كيلومترات مفتوحة'), services, 30.0),
    (s('Wi-Fi hotspot', 'إنترنت متنقل'), equipment, 15.0),
  ];
  for (final d in daily) {
    await Db.saveProduct(Product(name: d.$1, category: d.$2, kind: 'daily', price: d.$3));
  }
  // Fees charged once: (name, category, price)
  final once = [
    (s('Delivery to the customer', 'توصيل السيارة للعميل'), services, 50.0),
    (s('Collection from the customer', 'استلام السيارة من العميل'), services, 50.0),
    (s('Airport delivery', 'تسليم في المطار'), services, 75.0),
    (s('One-way return (other branch)', 'إرجاع في فرع آخر'), services, 150.0),
    (s('Car wash and cleaning', 'غسيل وتنظيف السيارة'), services, 40.0),
    (s('Smoking cleaning fee', 'رسوم تنظيف التدخين'), services, 200.0),
    (s('Lost key', 'فقدان المفتاح'), services, 500.0),
    (s('Cross-border permit', 'تصريح عبور الحدود'), services, 250.0),
  ];
  for (final o in once) {
    await Db.saveProduct(Product(name: o.$1, category: o.$2, kind: 'once', price: o.$3));
  }
  // Supplies kept in stock for the fleet: (name, price, cost, stock, unit)
  final parts = [
    (s('Engine oil 5W-30 (litre)', 'زيت محرك 5W-30 (لتر)'), 35.0, 24.0, 60.0, s('L', 'لتر')),
    (s('Oil filter', 'فلتر زيت'), 35.0, 20.0, 25.0, null),
    (s('Wiper blades (pair)', 'مساحات (زوج)'), 80.0, 45.0, 10.0, s('pair', 'زوج')),
    (s('Tyre 215/55 R17', 'إطار 215/55 R17'), 450.0, 340.0, 8.0, null),
  ];
  for (final p in parts) {
    await Db.saveProduct(Product(
        name: p.$1, category: supplies, kind: 'part', price: p.$2, cost: p.$3, stock: p.$4, lowStock: 3, trackStock: true, unit: p.$5));
  }
  await Db.saveParty(Party(kind: 'S', name: s('Auto service centre (sample)', 'مركز صيانة السيارات (مثال)')));
}

/// A few sample seasons with higher prices.
Future<void> addSampleSeasons() async {
  final ar = app.rtl;
  String s(String en, String a) => ar ? a : en;
  final y = DateTime.now().year;
  await Db.saveSeason(Season(name: s('Summer holidays', 'إجازة الصيف'), from: DateTime(y, 7, 1), to: DateTime(y, 8, 31), pct: 15));
  await Db.saveSeason(Season(name: s('National Day', 'اليوم الوطني'), from: DateTime(y, 9, 20), to: DateTime(y, 9, 25), pct: 20));
}
