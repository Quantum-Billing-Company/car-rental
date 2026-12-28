import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:car_rental_manager/app_state.dart';
import 'package:car_rental_manager/db.dart';
import 'package:car_rental_manager/models.dart';
import 'package:car_rental_manager/receipt.dart';
import 'package:car_rental_manager/reports_data.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Every report runs its SQL against a real SQLite file with a little data.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now();
  final from = DateTime(now.year, now.month);
  final to = DateTime(now.year, now.month + 1);

  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final f = File(await Db.path());
    if (f.existsSync()) f.deleteSync();
    await app.set('lang', 'en');

    await Db.saveProduct(Product(name: 'Child seat', category: 'Extras', kind: 'daily', price: 15));
    await Db.saveProduct(Product(name: 'Brake pads', kind: 'part', price: 10, cost: 6, stock: 2, lowStock: 5, trackStock: true));
    final ali = await Db.saveParty(Party(kind: 'C', name: 'Ali', phone: '0500000000', licenceNo: 'L-1'));
    final supplier = await Db.saveParty(Party(kind: 'S', name: 'Gulf Parts'));
    final staff = await Db.saveStaff(Staff(name: 'Sara', role: 'agent', commission: 10, salary: 3000));
    final car = await Db.saveVehicle(Vehicle(plate: 'ABC 1234', make: 'Toyota', model: 'Camry', category: 'midsize', mileage: 50000, rateDay: 100, kmDay: 300, extraKm: 0.5));
    final day = DateTime(now.year, now.month, 1, 10);
    final c = Contract(
      date: day,
      partyId: ali,
      vehicleId: car,
      outAt: day,
      dueAt: day.add(const Duration(days: 2)),
      staffId: staff,
      rateDay: 100,
      kmDay: 300,
      extraKm: 0.5,
      kmOut: 50000,
      fuelOut: 8,
      deposit: 500,
      items: [ContractItem(name: 'Child seat', kind: 'daily', qty: 1, price: 15)],
    );
    await Db.startContract(c);
    c
      ..returnedAt = day.add(const Duration(days: 2))
      ..kmIn = 50700
      ..fuelIn = 8;
    await Db.returnContract(c);
    final contractId = c.id!;
    await Db.saveFine(Fine(date: day.add(const Duration(hours: 3)), vehicleId: car, amount: 150, number: 'V-9'));
    await Db.saveMaintenance(Maintenance(vehicleId: car, date: day, km: 50000, kind: 'oil', cost: 120, done: true));
    // Tax inclusive at 15 %: 115 total of which 15 tax; Ali pays 100 and owes 15.
    await Db.saveSale(Sale(
      date: day,
      partyId: ali,
      staffId: staff,
      subtotal: 115,
      tax: 15,
      total: 115,
      paid: 100,
      method: 'card',
      contractId: contractId,
      vehicleId: car,
      mileage: 50700,
      items: [
        SaleItem(name: 'Rent', qty: 2, price: 30, cost: 0, kind: 'rent', staffId: staff, commissionPct: 10),
        SaleItem(name: 'Child seat', qty: 2, price: 7.5, cost: 0, kind: 'daily'),
        SaleItem(productId: 2, name: 'Brake pads', qty: 1, price: 14, cost: 6, kind: 'part'),
        SaleItem(name: 'Extra km', qty: 52, price: 0.5, cost: 0, kind: 'km'),
      ],
    ));
    final voided = await Db.saveSale(Sale(date: day, subtotal: 10, total: 10, paid: 10, items: [
      SaleItem(productId: 2, name: 'Brake pads', qty: 1, price: 10, cost: 6, kind: 'part'),
    ]));
    await Db.voidSale(voided);
    await Db.topUp(ali, 50, 10);
    await Db.saveAppointment(Appointment(start: day, name: 'Ali', kind: 'delivery', status: 'done', staffId: staff));
    await Db.saveExpense(Expense(date: day, category: 'Rent', amount: 50, note: 'Office'));
    await Db.savePurchase(
        Purchase(date: day, partyId: supplier, total: 40, paid: 30, items: [PurchaseItem(productId: 2, name: 'Brake pads', qty: 1, cost: 4)]),
        updateCost: false);
  });

  Map<String, String> rows(List<Section> sections) => {
        for (final s in sections)
          for (final r in s.$2) '${s.$1}/${r.$1}': r.$2,
      };

  test('every report builds, with a PDF', () async {
    for (final kind in ['financial_summary', ...reportKinds]) {
      final s = await reportSections(kind, from, to);
      expect(s, isNotEmpty, reason: kind);
      final pdf = await reportPdf(reportTitle(kind, from, to), s);
      expect(latin1.decode(pdf.sublist(0, 5)), '%PDF-', reason: kind);
    }
  });

  test('sales report leaves out voided invoices', () async {
    final r = rows(await reportSections('sales_report', from, to));
    expect(r['${tr('sales')}/${tr('invoices_count')}'], '1');
    expect(r['${tr('sales')}/${tr('due')}'], contains('15'));
    expect(r.keys, contains('${tr('by_method')}/${tr('card')} (1)'));
    expect(r.keys, contains('${tr('by_customer')}/Ali (1)'));
    expect(r['${tr('voided')}/${tr('invoices_count')}'], '1');
  });

  test('contracts, revenue, fleet, fines and customers', () async {
    final j = rows(await reportSections('contracts_report', from, to));
    expect(j['${tr('contracts_report')}/${tr('contracts_started')}'], '1');
    expect(j['${tr('contracts_report')}/${tr('cs_closed')}'], '1');
    expect(j['${tr('contracts_report')}/${tr('km_driven')}'], contains('700'));
    expect(j['${tr('contracts_report')}/${tr('contract_invoices')}'], contains('1'));
    final r = rows(await reportSections('revenue_report', from, to));
    expect(r.keys.any((k) => k.startsWith('${tr('revenue_report')}/${tr('rk_rent')} (1)')), isTrue);
    final f = rows(await reportSections('fleet_report', from, to));
    expect(f['${tr('vehicles')}/${tr('all_vehicles')}'], '1');
    expect(f.keys.any((k) => k.startsWith('${tr('profit_by_car')}/ABC 1234')), isTrue);
    final fines = rows(await reportSections('fines_report', from, to));
    expect(fines['${tr('fines_report')}/${tr('fines')}'], contains('150'));
    final c = rows(await reportSections('clients_report', from, to));
    expect(c['${tr('clients')}/${tr('topups')}'], contains('50'));
    expect(c['${tr('clients')}/${tr('bonus_given')}'], contains('10'));
    final s = rows(await reportSections('staff_report', from, to));
    expect(s.keys.any((k) => k.contains('Sara')), isTrue);
  });

  test('tax, balances, expenses, purchases and stock', () async {
    final tax = rows(await reportSections('tax_report', from, to));
    expect(tax.values, contains(contains('15')));
    // Ali owed 15 and then prepaid 60: no longer a receivable.
    final recv = rows(await reportSections('receivables', from, to));
    expect(recv.keys.any((k) => k.contains('Ali')), isFalse);
    final pay = rows(await reportSections('payables', from, to));
    expect(pay.keys.any((k) => k.contains('Gulf Parts')), isTrue);
    final exp = rows(await reportSections('expense_report', from, to));
    expect(exp.keys.any((k) => k.contains('/Rent (1)')), isTrue);
    final pur = rows(await reportSections('purchase_report', from, to));
    expect(pur.keys.any((k) => k.contains('Gulf Parts (1)')), isTrue);
    final inv = rows(await reportSections('inventory_report', from, to));
    expect(inv.keys.any((k) => k.endsWith('/Brake pads')), isTrue, reason: 'low stock');
  });
}
