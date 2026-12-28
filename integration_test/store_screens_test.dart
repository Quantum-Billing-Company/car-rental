// Store and website screenshots: fills a demo rental company and opens the
// main screens. Run by .github/workflows/screenshots.yml with
// --dart-define=SHOT_LANG=en or ar.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:car_rental_manager/app_state.dart';
import 'package:car_rental_manager/db.dart';
import 'package:car_rental_manager/device.dart';
import 'package:car_rental_manager/main.dart';
import 'package:car_rental_manager/models.dart';
import 'package:car_rental_manager/rental.dart';
import 'package:car_rental_manager/samples.dart';
import 'package:car_rental_manager/screens/calendar.dart';
import 'package:car_rental_manager/screens/contract_form.dart';
import 'package:car_rental_manager/screens/contracts.dart';
import 'package:car_rental_manager/screens/vehicles.dart';
import 'package:car_rental_manager/update_check.dart';
import 'package:path_provider/path_provider.dart';

const lang = String.fromEnvironment('SHOT_LANG', defaultValue: 'en');
final ar = lang == 'ar';
String s(String en, String a) => ar ? a : en;

late int contractShown;
late int carShown;
late Contract dueBack;
late Party renter;
late Vehicle freeCar;

Future<void> seed() async {
  await app.set('lang', lang);
  await app.set('store_name', s('Fast Lane Car Rental', 'المسار السريع لتأجير السيارات'));
  await app.set('country', 'SA');
  await app.set('currency', s('SAR', 'ر.س'));
  await app.set('tax_mode', 'exclusive');
  await app.set('tax_rate', '15');
  await app.set('sound', '0');
  await app.set('multi_staff', '1');
  await app.set('branches', s('Riyadh, Olaya\nKing Khalid Airport', 'الرياض، العليا\nمطار الملك خالد'));
  await addSamplePriceList();
  await addSampleSeasons();
  final products = await Db.products();
  ContractItem extra(String en, String a, {int qty = 1}) {
    final p = products.firstWhere((x) => x.name == s(en, a));
    return ContractItem(productId: p.id, name: p.name, kind: p.kind, qty: qty.toDouble(), price: p.price);
  }

  final me = Staff(name: s('Huda Al-Harbi', 'هدى الحربي'), role: 'agent');
  final driver = Staff(name: s('Sami Ahmed', 'سامي أحمد'), role: 'driver');
  final mech = Staff(name: s('Khalid Saeed', 'خالد سعيد'), role: 'mechanic');
  for (final st in [me, driver, mech]) {
    await Db.saveStaff(st);
  }
  await app.set('main_staff_id', '${me.id}');

  final branches = app.branches;
  final now = DateTime.now();
  final clients = <Party>[];
  for (final (i, (name, phone, nat)) in [
    (s('Omar Al-Qahtani', 'عمر القحطاني'), '0551234567', s('Saudi', 'سعودي')),
    (s('Fatimah Al-Zahrani', 'فاطمة الزهراني'), '0559876543', s('Saudi', 'سعودية')),
    (s('Ahmed Hassan', 'أحمد حسن'), '0503344556', s('Egyptian', 'مصري')),
    (s('Khalid Al-Shehri', 'خالد الشهري'), '0541122334', s('Saudi', 'سعودي')),
    (s('Noura Al-Otaibi', 'نورة العتيبي'), '0567788990', s('Saudi', 'سعودية')),
    (s('John Miller', 'جون ميلر'), '0532211445', s('British', 'بريطاني')),
  ].indexed) {
    final c = Party(
      kind: 'C',
      name: name,
      phone: phone,
      nationality: nat,
      idType: i == 5 ? 'passport' : (i == 2 ? 'iqama' : 'national'),
      idNo: '${1010203040 + i * 1111}',
      idExpiry: now.add(Duration(days: 400 + i * 90)),
      birthDate: DateTime(1985 + i, 3 + i, 10),
      licenceNo: 'L-${55001 + i}',
      licenceExpiry: now.add(Duration(days: 300 + i * 120)),
    );
    await Db.saveParty(c);
    clients.add(c);
  }
  await Db.saveParty(Party(
      kind: 'C', name: s('Al Noor Trading Co.', 'شركة النور للتجارة'), phone: '0114567890', vatNo: '300000000000003', crNo: '1010101010'));
  await Db.topUp(clients[0].id!, 1000, 50);
  await Db.saveParty(Party(kind: 'S', name: s('Gulf Auto Parts', 'الخليج لقطع الغيار')));

  final cars = <Vehicle>[];
  for (final (plate, make, model, year, cat, seats, km, day, week, month, color) in [
    (s('ABC 1234', 'أ ب ح 1234'), 'Toyota', 'Camry', 2024, 'midsize', 5, 24500, 180.0, 1080.0, 3600.0, s('White', 'أبيض')),
    (s('KSA 5521', 'ر س ع 5521'), 'Hyundai', 'Accent', 2024, 'economy', 5, 18200, 120.0, 700.0, 2400.0, s('Silver', 'فضي')),
    (s('RNT 8803', 'ن ط ك 8803'), 'Nissan', 'Patrol', 2023, 'suv', 7, 43000, 450.0, 2700.0, 9500.0, s('Black', 'أسود')),
    (s('LXS 7070', 'ل س ص 7070'), 'Lexus', 'ES 350', 2024, 'luxury', 5, 12800, 550.0, 3300.0, 11000.0, s('Grey', 'رمادي')),
    (s('KIA 3390', 'ك ي ا 3390'), 'Kia', 'Sportage', 2025, 'suv', 5, 8400, 260.0, 1550.0, 5200.0, s('Red', 'أحمر')),
    (s('RNT 8810', 'ن ط ك 8810'), 'Toyota', 'Hiace', 2023, 'van', 12, 72000, 350.0, 2100.0, 7000.0, s('White', 'أبيض')),
    (s('ELN 4412', 'ع ل ن 4412'), 'Hyundai', 'Elantra', 2024, 'compact', 5, 21000, 150.0, 900.0, 3000.0, s('Blue', 'أزرق')),
    (s('YUK 9001', 'ي و ك 9001'), 'GMC', 'Yukon', 2024, 'suv', 8, 30500, 600.0, 3600.0, 12000.0, s('Black', 'أسود')),
  ]) {
    final v = Vehicle(
      plate: plate,
      make: make,
      model: model,
      year: year,
      category: cat,
      seats: seats,
      transmission: 'auto',
      fuel: 'petrol',
      tank: cat == 'suv' || cat == 'van' ? 80 : 55,
      mileage: km,
      color: color,
      rateDay: day,
      rateWeek: week,
      rateMonth: month,
      kmDay: cat == 'luxury' ? 250 : 300,
      extraKm: day >= 400 ? 1.0 : 0.5,
      deposit: day >= 400 ? 3000 : 1000,
      branch: branches.first,
      insuranceExpiry: now.add(const Duration(days: 220)),
      registrationExpiry: now.add(const Duration(days: 300)),
      nextServiceKm: (km ~/ 10000 + 1) * 10000,
    );
    await Db.saveVehicle(v);
    cars.add(v);
  }
  // Papers expiring soon, for the attention list.
  cars[5].insuranceExpiry = now.add(const Duration(days: 9));
  await Db.saveVehicle(cars[5]);

  Contract terms(int car, int client, DateTime out, int days, List<ContractItem> items) {
    final v = cars[car];
    return Contract(
      date: out,
      partyId: clients[client].id,
      vehicleId: v.id,
      staffId: me.id,
      branchOut: branches.first,
      branchIn: branches.first,
      outAt: out,
      dueAt: out.add(Duration(days: days)),
      rateDay: v.rateDay,
      rateWeek: v.rateWeek,
      rateMonth: v.rateMonth,
      kmDay: v.kmDay,
      extraKm: v.extraKm,
      kmOut: v.mileage,
      fuelOut: 8,
      deposit: v.deposit,
      depositMethod: 'card',
      damageOut: {'rear_bumper': 'scratch'},
      items: items,
    );
  }

  final hour = DateTime(now.year, now.month, now.day, now.hour);
  // On rent: one due back today, one overdue, two out for longer.
  final open = [
    terms(0, 0, hour.subtract(const Duration(days: 3, hours: 2)), 3, [extra('Child seat', 'كرسي أطفال'), extra('GPS navigation', 'جهاز ملاحة GPS')]),
    terms(2, 1, hour.subtract(const Duration(days: 5)), 4, [extra('Full insurance (zero excess)', 'تأمين شامل بدون تحمل')]),
    terms(3, 5, hour.subtract(const Duration(days: 2)), 7, [extra('Airport delivery', 'تسليم في المطار'), extra('Extra driver', 'سائق إضافي')]),
    terms(4, 3, hour.subtract(const Duration(days: 10)), 30, []),
  ];
  for (final c in open) {
    await Db.startContract(c);
  }
  contractShown = open[2].id!;
  dueBack = (await Db.contract(open[0].id))!;
  renter = clients[4];
  freeCar = cars[6];
  // Reservations.
  for (final c in [
    terms(1, 2, hour.add(const Duration(days: 1, hours: 2)), 3, [extra('Child seat', 'كرسي أطفال')]),
    terms(7, 4, hour.add(const Duration(days: 3)), 5, [extra('Delivery to the customer', 'توصيل السيارة للعميل')]),
    terms(6, 0, hour.add(const Duration(days: 8)), 2, []),
  ]) {
    c.status = 'reserved';
    await Db.saveContract(c);
  }
  // Returned and invoiced.
  for (final (i, c) in [
    terms(1, 3, hour.subtract(const Duration(days: 12)), 4, [extra('GPS navigation', 'جهاز ملاحة GPS')]),
    terms(6, 2, hour.subtract(const Duration(days: 20)), 7, []),
    terms(0, 1, hour.subtract(const Duration(days: 25)), 2, [extra('Child seat', 'كرسي أطفال')]),
  ].indexed) {
    await Db.startContract(c);
    c
      ..returnedAt = c.dueAt.add(Duration(hours: i))
      ..kmIn = c.kmOut + 900 + i * 400
      ..fuelIn = 8 - i
      ..damageIn = {'rear_bumper': 'scratch'};
    await Db.returnContract(c);
    final (_, _, lines) = contractCharges(c, kmIn: c.kmIn, fuelIn: c.fuelIn, tank: cars[c.vehicleId == cars[0].id ? 0 : 1].tank);
    final sub = chargesTotal(lines);
    final (tax, total) = app.applyTax(sub);
    await Db.saveSale(Sale(
      date: c.returnedAt!,
      partyId: c.partyId,
      staffId: me.id,
      subtotal: sub,
      tax: tax,
      total: total,
      paid: total,
      method: 'card',
      contractId: c.id,
      vehicleId: c.vehicleId,
      mileage: c.kmIn!,
      items: [for (final l in lines) l.toItem()],
    ));
    await Db.returnDeposit(c.id!, c.deposit);
  }
  carShown = cars[0].id!;
  // In the workshop, and its history.
  await Db.saveMaintenance(Maintenance(
      vehicleId: cars[5].id!, date: now.subtract(const Duration(days: 1)), km: cars[5].mileage, kind: 'tyres', cost: 1800,
      note: s('Four new tyres', 'أربعة إطارات جديدة'), done: false));
  await Db.saveMaintenance(Maintenance(
      vehicleId: cars[0].id!, date: now.subtract(const Duration(days: 40)), km: 20000, kind: 'service', cost: 650,
      note: s('20,000 km service', 'صيانة 20,000 كم'), done: true));
  final fine = Fine(
      date: now.subtract(const Duration(days: 11)),
      vehicleId: cars[1].id,
      amount: 300,
      number: 'SAHER-118204',
      description: s('Speeding, King Fahd Road', 'سرعة زائدة، طريق الملك فهد'));
  await Db.saveFine(fine);
  final day = DateTime(now.year, now.month, now.day);
  await Db.saveAppointment(Appointment(
      start: day.add(const Duration(hours: 11)), name: clients[4].name, partyId: clients[4].id, vehicleId: cars[7].id,
      staffId: driver.id, kind: 'delivery', address: s('Hittin, Riyadh', 'حطين، الرياض')));
  await Db.saveAppointment(Appointment(
      start: day.add(const Duration(hours: 17)), name: clients[0].name, partyId: clients[0].id, vehicleId: cars[0].id,
      staffId: driver.id, kind: 'collection', address: s('Olaya, Riyadh', 'العليا، الرياض')));
  await Db.saveExpense(Expense(date: now.subtract(const Duration(days: 1)), category: s('Rent', 'إيجار'), amount: 9000));
  await app.set('onboarded', '1');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('store screens $lang', (t) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/store_shots_$lang.db');
    if (f.existsSync()) f.deleteSync();
    Db.overridePath = f.path;
    Device.overrideDir = dir.path;
    await Device.load();
    await app.load();
    await seed();

    await t.pumpWidget(const CarRentalApp());
    await binding.convertFlutterSurfaceToImage();

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 150));
      }
    }

    var n = 0;
    Future<void> shot(String name) async {
      await settle();
      n++;
      await binding.takeScreenshot('${lang}_${n.toString().padLeft(2, '0')}_$name');
    }

    Future<void> home() async {
      navKey.currentState?.popUntil((r) => r.isFirst);
      await settle();
    }

    Future<void> push(Widget w) async {
      navKey.currentState?.push(MaterialPageRoute(builder: (_) => w));
      await settle();
    }

    Future<bool> open(String label) async {
      final f = find.text(label);
      if (f.evaluate().isEmpty) return false;
      await t.tap(f.last);
      await settle();
      return true;
    }

    await shot('home');
    await push(const ContractsScreen());
    await shot('contracts');
    await home();
    await push(ContractScreen(id: contractShown));
    await shot('contract');
    await home();
    await push(ContractForm(customer: renter, vehicle: freeCar, start: true));
    await shot('check_out');
    await home();
    final car = await Db.vehicle(dueBack.vehicleId);
    await push(ReturnScreen(contract: dueBack, vehicle: car, seasons: await Db.seasons()));
    await shot('return');
    await home();
    await push(const CalendarScreen());
    await shot('availability');
    await home();
    await push(const VehiclesScreen());
    await shot('fleet');
    await home();
    await push(VehicleScreen(id: carShown));
    await shot('vehicle');
    await home();
    if (await open(tr('reports'))) await shot('reports');
    await home();
  });
}
