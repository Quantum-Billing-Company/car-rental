import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:car_rental_manager/app_state.dart';
import 'package:car_rental_manager/db.dart';
import 'package:car_rental_manager/models.dart';
import 'package:car_rental_manager/print_docs.dart';
import 'package:car_rental_manager/rental.dart';
import 'package:car_rental_manager/samples.dart';
import 'package:car_rental_manager/screens/sell.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A rental on a real SQLite file: the price engine, a reservation and its
/// clash check, the car going out, extending, the return with extra
/// kilometres, fuel and damage, the invoice, the deposit, fines,
/// maintenance and the home screen's counts.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Party huda;
  late Vehicle camry;

  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('rental');
    Db.overridePath = '${dir.path}/rental.db';
    await app.load();
    await app.set('lang', 'en');
    await app.set('sound', '0');
    await addSamplePriceList();
    huda = Party(
      kind: 'C',
      name: 'Huda',
      phone: '0551234567',
      idType: 'national',
      idNo: '1012345678',
      licenceNo: 'L-55555',
      licenceExpiry: DateTime.now().add(const Duration(days: 400)),
      birthDate: DateTime(1990, 5, 1),
    );
    await Db.saveParty(huda);
    camry = Vehicle(
      plate: 'ABC 1234',
      make: 'Toyota',
      model: 'Camry',
      year: 2023,
      category: 'midsize',
      mileage: 20000,
      rateDay: 150,
      rateWeek: 900,
      rateMonth: 3000,
      kmDay: 300,
      extraKm: 0.5,
      deposit: 1000,
      tank: 60,
    );
    await Db.saveVehicle(camry);
  });

  Contract terms(DateTime out, DateTime due) => Contract(
        date: out,
        partyId: huda.id,
        vehicleId: camry.id,
        outAt: out,
        dueAt: due,
        rateDay: camry.rateDay,
        rateWeek: camry.rateWeek,
        rateMonth: camry.rateMonth,
        kmDay: camry.kmDay,
        extraKm: camry.extraKm,
        kmOut: 20000,
        fuelOut: 8,
        deposit: camry.deposit,
      );

  group('the price engine', () {
    test('rental days: 24-hour days, grace, late hours and a whole day', () {
      final out = DateTime(2026, 1, 1, 10);
      expect(rentalPeriod(out, out.add(const Duration(hours: 5)), grace: 1, fullDayAfter: 4), (1, 0));
      expect(rentalPeriod(out, out.add(const Duration(days: 3)), grace: 1, fullDayAfter: 4), (3, 0));
      // Within the grace hour: free.
      expect(rentalPeriod(out, out.add(const Duration(days: 3, minutes: 50)), grace: 1, fullDayAfter: 4), (3, 0));
      // Two and a half hours late: three late hours.
      expect(rentalPeriod(out, out.add(const Duration(days: 3, hours: 2, minutes: 30)), grace: 1, fullDayAfter: 4), (3, 3));
      // Five hours late: a whole extra day.
      expect(rentalPeriod(out, out.add(const Duration(days: 3, hours: 5)), grace: 1, fullDayAfter: 4), (4, 0));
    });

    test('months, weeks and days, never more than the next price up', () {
      expect(rentParts(3, 150, 900, 3000), [('day', 3, 150.0)]);
      // Six days cost more than a week: a week is charged.
      expect(rentParts(6, 150, 850, 3000), [('week', 1, 850.0)]);
      expect(rentParts(10, 150, 900, 3000), [('week', 1, 900.0), ('day', 3, 150.0)]);
      // Four weeks and a day cost more than a month: a month.
      expect(rentParts(29, 150, 900, 3000), [('month', 1, 3000.0)]);
      expect(rentParts(33, 150, 900, 3000), [('month', 1, 3000.0), ('day', 3, 150.0)]);
      // No weekly or monthly price: days only.
      expect(rentParts(9, 150, 0, 0), [('day', 9, 150.0)]);
    });

    test('a return with extra km, missing fuel, a season, extras and damage', () {
      final out = DateTime(2026, 7, 30, 10);
      final c = terms(out, out.add(const Duration(days: 3)))
        ..items = [
          ContractItem(name: 'Child seat', kind: 'daily', qty: 1, price: 15),
          ContractItem(name: 'Delivery', kind: 'once', qty: 1, price: 50),
          ContractItem(name: 'Damage: rear bumper', kind: 'damage', qty: 1, price: 300),
        ];
      final summer = Season(name: 'Summer', from: DateTime(2026, 7, 1), to: DateTime(2026, 7, 31), pct: 20);
      final (days, hours, lines) = contractCharges(c,
          at: out.add(const Duration(days: 3, hours: 2, minutes: 10)), kmIn: 21100, fuelIn: 4, tank: 60, seasons: [summer]);
      expect((days, hours), (3, 3));
      Charge line(String kind) => lines.firstWhere((l) => l.kind == kind);
      expect(line('rent').total, 450);
      // Two of the three days (July 30 and 31) are in the summer season: +20%.
      expect(line('season').qty, 2);
      expect(line('season').total, 60);
      // Three late hours at 25% of the day.
      expect(line('late').total, 3 * 37.5);
      // 1,100 km driven, 900 included: 200 km at 0.5.
      expect(line('km').qty, 200);
      expect(line('km').total, 100);
      // Half a 60-litre tank missing at the default 2.33 a litre.
      expect(line('fuel').qty, 30);
      expect(line('fuel').total, 69.9);
      expect(lines.firstWhere((l) => l.name == 'Child seat').total, 45);
      expect(line('once').total, 50);
      expect(line('damage').total, 300);
      expect(chargesTotal(lines), 450 + 60 + 112.5 + 100 + 69.9 + 45 + 50 + 300);
    });

    test('unlimited kilometres charge nothing for driving', () {
      final out = DateTime(2026, 1, 1, 10);
      final c = terms(out, out.add(const Duration(days: 1)))..kmDay = 0;
      final (_, _, lines) = contractCharges(c, kmIn: 25000, fuelIn: 8);
      expect(lines.where((l) => l.kind == 'km'), isEmpty);
    });
  });

  test('renter checks: blocked, licence, age', () {
    final now = DateTime(2026, 6, 1);
    expect(renterProblems(huda, now.add(const Duration(days: 3)), now: now), isEmpty);
    final young = Party(kind: 'C', name: 'Young', licenceNo: 'X', birthDate: DateTime(2008, 1, 1));
    expect(renterProblems(young, now, now: now), contains('under_age'));
    final expiring = Party(kind: 'C', name: 'Old licence', licenceNo: 'X', licenceExpiry: now.add(const Duration(days: 2)));
    expect(renterProblems(expiring, now.add(const Duration(days: 5)), now: now), contains('licence_expires'));
    expect(renterProblems(Party(kind: 'C', name: 'No papers', blocked: true), now, now: now), containsAll(['renter_blocked', 'no_licence']));
  });

  test('a reservation holds the car: an overlapping booking clashes, the next one does not', () async {
    final start = DateTime.now().add(const Duration(days: 10));
    final r = terms(start, start.add(const Duration(days: 3)))..status = 'reserved';
    await Db.saveContract(r);
    expect((await Db.vehicle(camry.id))!.state, 'reserved');
    final clash = await Db.clashFor(camry.id!, start.add(const Duration(days: 1)), start.add(const Duration(days: 5)));
    expect(clash?.id, r.id);
    expect(await Db.clashFor(camry.id!, start.add(const Duration(days: 3)), start.add(const Duration(days: 4))), isNull);
    expect(await Db.cancelContract(r.id!), isTrue);
    expect((await Db.contract(r.id))!.status, 'cancelled');
    expect(await Db.clashFor(camry.id!, start, start.add(const Duration(days: 1))), isNull);
  });

  test('a rental from hand-over to invoice and deposit', () async {
    final out = DateTime.now().subtract(const Duration(days: 3, hours: 2));
    final c = terms(out, out.add(const Duration(days: 3)))
      ..kmOut = 20000
      ..damageOut = {'rear_bumper': 'scratch'}
      ..items = [ContractItem(name: 'Child seat', kind: 'daily', qty: 1, price: 15)];
    await Db.startContract(c);
    expect(c.status, 'open');
    var car = (await Db.vehicle(camry.id))!;
    expect(car.state, 'rented');
    expect(car.rentedTo, 'Huda');
    expect(c.isOverdue(), isTrue);
    expect((await Db.board()).overdue, 1);
    // An advance of 300 is taken: the renter has 300 to spend.
    await Db.addPayment(huda.id!, 300, 'advance');
    expect((await Db.party(huda.id!))!.credit, 300);

    // Back with 1,200 km driven, a quarter tank missing and a new dent.
    c
      ..returnedAt = DateTime.now()
      ..kmIn = 21200
      ..fuelIn = 6
      ..damageIn = {'rear_bumper': 'scratch', 'front_left_door': 'dent'};
    expect(c.newDamage, ['front_left_door']);
    await Db.returnContract(c);
    final back = (await Db.contract(c.id))!;
    expect(back.status, 'closed');
    car = (await Db.vehicle(camry.id))!;
    expect(car.mileage, 21200);
    expect(car.state, 'available');

    // The invoice from the charges: rent, late hours, km, fuel, the seat.
    final (_, _, lines) = contractCharges(back, kmIn: back.kmIn, fuelIn: back.fuelIn, tank: 60);
    final cart = Cart()
      ..setCustomer(await Db.party(huda.id!))
      ..fromContract(back, lines);
    expect(cart.lines.length, lines.length);
    final total = cart.total;
    final saleId = await Db.saveSale(Sale(
      date: DateTime.now(),
      partyId: huda.id,
      subtotal: cart.subtotal,
      discount: cart.discount,
      total: total,
      paid: 300,
      method: 'wallet',
      items: cart.items(),
      contractId: back.id,
      vehicleId: back.vehicleId,
      mileage: 21200,
    ));
    final billed = (await Db.contract(c.id))!;
    expect(billed.saleId, saleId);
    // The deposit pays the rest; the remainder goes back.
    final sale = (await Db.sale(saleId))!;
    expect(sale.due, closeTo(total - 300, 0.01));
    await Db.payFromDeposit(c.id!, sale.due);
    var settled = (await Db.contract(c.id))!;
    expect(settled.depositUsed, closeTo(total - 300, 0.01));
    await Db.returnDeposit(c.id!, settled.depositHeld);
    settled = (await Db.contract(c.id))!;
    expect(settled.depositHeld, closeTo(0, 0.001));
    expect((await Db.sale(saleId))!.due, closeTo(0, 0.01));
    expect((await Db.party(huda.id!))!.balance, closeTo(0, 0.01));
    expect(await Db.depositsHeld(), 0);
    // A void frees the contract to be invoiced again.
    await Db.voidSale(saleId);
    expect((await Db.contract(c.id))!.saleId, isNull);
  });

  test('a fine finds its renter from the contract the car was on, and is charged', () async {
    final past = (await Db.contracts(statuses: ['closed'])).first;
    final f = Fine(date: past.outAt.add(const Duration(hours: 5)), vehicleId: camry.id, amount: 300, number: 'V-1', description: 'Speeding');
    await Db.saveFine(f);
    expect(f.contractId, past.id);
    expect(f.partyId, huda.id);
    final before = (await Db.party(huda.id!))!.balance;
    expect(await Db.chargeFine(f.id!), isTrue);
    expect((await Db.party(huda.id!))!.balance, closeTo(before + 300, 0.01));
    expect((await Db.fine(f.id!))!.status, 'charged');
    // Not charged twice; not counted as money received.
    expect(await Db.chargeFine(f.id!), isFalse);
    final ledger = await Db.partyLedger((await Db.party(huda.id!))!);
    expect(ledger.where((r) => r['type'] == 'charge').length, 1);
    // A fine on a day with no contract has no renter.
    final orphan = Fine(date: DateTime(2020, 1, 1), vehicleId: camry.id, amount: 100);
    await Db.saveFine(orphan);
    expect(orphan.partyId, isNull);
    expect(await Db.chargeFine(orphan.id!), isFalse);
  });

  test('open maintenance keeps the car off the rental list until it is done', () async {
    final m = Maintenance(vehicleId: camry.id!, date: DateTime.now(), km: 21300, kind: 'service', cost: 450, done: false);
    await Db.saveMaintenance(m);
    var car = (await Db.vehicle(camry.id))!;
    expect(car.state, 'maintenance');
    expect(car.rentable, isFalse);
    m.done = true;
    await Db.saveMaintenance(m, nextKm: 31300, nextDate: DateTime.now().add(const Duration(days: 180)));
    car = (await Db.vehicle(camry.id))!;
    expect(car.state, 'available');
    expect(car.mileage, 21300);
    expect(car.nextServiceKm, 31300);
    final st = await Db.vehicleStats(camry.id!);
    expect(st.maintenance, 450);
    expect(st.contracts, 1);
    final r = await Db.report(DateTime.now().subtract(const Duration(days: 1)), DateTime.now().add(const Duration(days: 1)));
    expect(r.expenseByCategory.any((e) => e.$1 == maintenanceCategory && e.$2 == 450), isTrue);
  });

  test('papers expiring and service due need attention', () async {
    final v = Vehicle(plate: 'XYZ 9', insuranceExpiry: DateTime.now().add(const Duration(days: 5)), rateDay: 100);
    await Db.saveVehicle(v);
    final attention = await Db.vehicles(attention: true);
    expect(attention.map((x) => x.plate), contains('XYZ 9'));
    expect(v.expiring().single.$1, 'insurance');
    final b = await Db.board();
    expect(b.alerts, greaterThanOrEqualTo(1));
    expect(b.fleet, 2);
  });

  test('messages fill in the contract', () {
    final c = terms(DateTime(2026, 3, 1, 9), DateTime(2026, 3, 4, 9))
      ..id = 42
      ..partyName = 'Huda'
      ..plate = 'ABC 1234'
      ..vehicleTitle = 'Toyota Camry 2023';
    final m = contractMessage(c);
    expect(m, contains('Huda'));
    expect(m, contains('00042'));
    expect(m, contains('ABC 1234'));
    expect(m, contains('2026/03/04'));
    expect(contractMessage(c, key: 'overdue_msg'), contains('2026/03/04'));
  });

  test('the rental agreement and statement build', () async {
    final all = await Db.contracts(statuses: ['closed', 'cancelled']);
    for (final c in all) {
      final full = (await Db.contract(c.id))!;
      final pdf = await contractPdf(full);
      expect(pdf.length, greaterThan(2000));
    }
    final ar = await () async {
      await app.set('lang', 'ar');
      final b = await contractPdf((await Db.contract(all.first.id))!);
      await app.set('lang', 'en');
      return b;
    }();
    expect(ar.length, greaterThan(2000));
    expect((await statementPdf((await Db.party(huda.id!))!)).length, greaterThan(1000));
  });
}
