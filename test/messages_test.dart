import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:car_rental_manager/booking.dart';
import 'package:car_rental_manager/models.dart';
import 'package:car_rental_manager/rental.dart';

void main() {
  setUpAll(() => initializeDateFormatting());

  // No settings loaded: Arabic is the default language and the built-in
  // message wording is used.
  test('booking confirmation and reminder fill every field', () {
    final a = Appointment(
      start: DateTime(2026, 12, 9, 16, 5),
      name: 'Ali',
      phone: '0500000000',
      plate: 'ABC 1234',
      note: 'Airport terminal 5',
      staffName: 'Sami',
      contractId: 42,
      kind: 'delivery',
    );
    final confirm = bookingMessage(a);
    final remind = bookingMessage(a, reminder: true);
    for (final m in [confirm, remind]) {
      expect(m, contains('Ali'));
      expect(m, contains('2026/12/09'));
      expect(m, contains('16:05'));
      expect(m, isNot(contains('{')));
      expect(m, isNot(contains('kind_')));
    }
    expect(confirm, contains('Airport terminal 5'));
    expect(confirm, isNot(remind));
  });

  test('a booking without a car or note leaves no gaps', () {
    final m = bookingMessage(Appointment(start: DateTime(2026, 1, 2, 9), name: 'Mona'));
    expect(m, isNot(contains('{')));
    expect(m, isNot(contains('  ')));
    expect(m, isNot(endsWith(' ')));
  });

  Contract contract() => Contract(
        id: 42,
        date: DateTime(2026, 12, 9, 10),
        partyName: 'Huda',
        plate: 'ABC 1234',
        vehicleTitle: 'Toyota Camry 2023',
        outAt: DateTime(2026, 12, 9, 10),
        dueAt: DateTime(2026, 12, 12, 10),
        rateDay: 150,
        kmDay: 300,
        kmOut: 84500,
        deposit: 1000,
        items: [ContractItem(name: 'Child seat', kind: 'daily', price: 15)],
      );

  test('contract messages fill every field', () {
    final c = contract();
    for (final key in ['contract_msg', 'reservation_msg', 'reminder_msg', 'overdue_msg', 'thanks_msg']) {
      final m = contractMessage(c, key: key);
      expect(m, contains('Huda'), reason: key);
      expect(m, isNot(contains('{')), reason: key);
    }
    final m = contractMessage(c);
    expect(m, contains('00042'));
    expect(m, contains('ABC 1234'));
    expect(m, contains('2026/12/12'));
    expect(m, contains('300'));
    expect(m, contains('1,000'));
    expect(contractMessage(c..kmDay = 0), isNot(contains('{km}')));
  });

  test('a booking round trips through the database map', () {
    final a = Appointment(
        start: DateTime(2026, 12, 9, 23, 30),
        minutes: 45,
        name: 'X',
        staffId: 2,
        contractId: 4,
        vehicleId: 9,
        address: 'Olaya',
        reminded: true,
        kind: 'delivery');
    expect(a.end, DateTime(2026, 12, 10, 0, 15));
    final b = Appointment.fromMap({...a.toMap(), 'id': 5, 'staff_name': 'Sami', 'plate': 'ABC 1'});
    expect(b.id, 5);
    expect(b.minutes, 45);
    expect(b.staffName, 'Sami');
    expect(b.contractId, 4);
    expect(b.vehicleId, 9);
    expect(b.plate, 'ABC 1');
    expect(b.reminded, isTrue);
    expect(b.kind, 'delivery');
    expect(b.open, isTrue);
    expect(Appointment.fromMap({...a.toMap(), 'status': 'done'}).open, isFalse);
  });

  test('invoice and contract lines keep kind, note, staff and commission', () {
    final it = SaleItem(name: 'GPS', qty: 3, price: 20, cost: 0, kind: 'daily', note: '3 days', staffId: 3, commissionPct: 5);
    final back = SaleItem.fromMap({...it.toMap(), 'staff_name': 'Sara'});
    expect(back.kind, 'daily');
    expect(back.note, '3 days');
    expect(back.staffId, 3);
    expect(back.commissionPct, 5);
    expect(back.staffName, 'Sara');
    final c = ContractItem(name: 'Child seat', kind: 'daily', qty: 2, price: 15);
    expect(c.totalFor(3), 90);
    expect(ContractItem(name: 'Delivery', kind: 'once', price: 50).totalFor(3), 50);
    final cb = ContractItem.fromMap({...c.toMap(), 'id': 1});
    expect(cb.kind, 'daily');
    expect(cb.qty, 2);
    expect(c.copy().name, 'Child seat');
  });

  test('a price list item round trips', () {
    final p = Product(name: 'Child seat', kind: 'daily', barcode: 'CS1', brand: 'Joie', price: 15);
    final back = Product.fromMap({...p.toMap(), 'id': 1});
    expect(back.kind, 'daily');
    expect(back.brand, 'Joie');
    expect(back.isDaily, isTrue);
    expect(Product(name: 'Wiper', kind: 'part').isPart, isTrue);
  });

  test('a contract: overdue, due today, no-show, driven, deposit', () {
    final c = contract()..status = 'open';
    expect(c.isOverdue(DateTime(2026, 12, 12, 11)), isTrue);
    expect(c.isOverdue(DateTime(2026, 12, 12, 9)), isFalse);
    expect(c.dueToday(DateTime(2026, 12, 12, 9)), isTrue);
    expect(c.ticket, '00042');
    final r = contract()..status = 'reserved';
    expect(r.isNoShow(DateTime(2026, 12, 9, 13)), isTrue);
    expect(r.isNoShow(DateTime(2026, 12, 9, 11)), isFalse);
    c
      ..kmIn = 85400
      ..depositUsed = 300
      ..depositReturned = 500;
    expect(c.driven, 900);
    expect(c.depositHeld, 200);
  });

  test('a contract round trips with its condition and photos', () {
    final c = contract()
      ..status = 'closed'
      ..partyId = 1
      ..vehicleId = 2
      ..fuelOut = 8
      ..fuelIn = 6
      ..damageOut = {'rear_bumper': 'scratch'}
      ..damageIn = {'rear_bumper': 'scratch', 'front_left_door': 'dent', 'item_spare_tyre': 'missing'}
      ..photosOut = ['/p/a.jpg', '/p/b.jpg'];
    final b = Contract.fromMap({...c.toMap(), 'id': 9, 'plate': 'ABC 1'}, c.items);
    expect(b.damageOut, {'rear_bumper': 'scratch'});
    expect(b.newDamage, containsAll(['front_left_door', 'item_spare_tyre']));
    expect(b.newDamage, isNot(contains('rear_bumper')));
    expect(b.photosOut, ['/p/a.jpg', '/p/b.jpg']);
    expect(b.fuelIn, 6);
    expect(b.items.single.name, 'Child seat');
    expect(Contract.decodeMap('not json'), isEmpty);
    expect(Contract.decodeList('not json'), isEmpty);
  });

  test('a season covers its days, including across the new year', () {
    final s = Season(name: 'Winter', from: DateTime(2026, 12, 20), to: DateTime(2027, 1, 5), pct: 15);
    expect(s.covers(DateTime(2026, 12, 31)), isTrue);
    expect(s.covers(DateTime(2027, 1, 5, 18)), isTrue);
    expect(s.covers(DateTime(2027, 1, 6)), isFalse);
  });

  test('a car: title, plate key, service due, papers and state', () {
    final v = Vehicle(plate: 'abc-1234', make: 'Toyota', model: 'Camry', year: 2023, mileage: 9000, nextServiceKm: 10000, rateDay: 150);
    expect(v.title, 'Toyota Camry 2023');
    expect(v.label, 'abc-1234 · Toyota Camry 2023');
    expect(Vehicle.plateKey(' abc 1234 '), 'ABC1234');
    expect(v.serviceDue(DateTime(2026)), isFalse);
    expect(v.serviceDue(DateTime(2026), 10000), isTrue);
    expect(v.state, 'available');
    expect(v.rentable, isTrue);
    final back = Vehicle.fromMap({...v.toMap(), 'id': 3, 'c_id': 7, 'c_status': 'open', 'c_party': 'Huda'});
    expect(back.plate, 'abc-1234');
    expect(back.state, 'rented');
    expect(back.rentedTo, 'Huda');
    expect(back.rentable, isFalse);
    expect(v.toMap()['plate_key'], 'ABC1234');
    final papers = Vehicle(plate: 'X', insuranceExpiry: DateTime(2026, 1, 10), registrationExpiry: DateTime(2027, 6, 1));
    expect(papers.expiring(30, DateTime(2026)).map((e) => e.$1), ['insurance']);
    expect(Vehicle(plate: 'X').title, '');
  });

  test('a renter: age from the birth date', () {
    final p = Party(kind: 'C', name: 'Huda', birthDate: DateTime(2000, 6, 15));
    expect(p.ageAt(DateTime(2026, 6, 14)), 25);
    expect(p.ageAt(DateTime(2026, 6, 15)), 26);
    expect(Party(kind: 'C', name: 'X').ageAt(DateTime(2026)), isNull);
  });
}
