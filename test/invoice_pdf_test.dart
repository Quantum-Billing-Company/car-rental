import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:car_rental_manager/app_state.dart';
import 'package:car_rental_manager/db.dart';
import 'package:car_rental_manager/escpos.dart';
import 'package:car_rental_manager/models.dart';
import 'package:car_rental_manager/receipt.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // In the app, Flutter's localizations load the date formats.
  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    Db.overridePath = '${Directory.systemTemp.createTempSync('pdf').path}/pdf.db';
  });

  // No customer id: the PDF is built without touching the database.
  Sale sale(int lines) => Sale(
        id: 42,
        date: DateTime(2026, 12, 7, 10, 30),
        partyName: 'Huda Al-Harbi',
        partyPhone: '0551234567',
        subtotal: 100,
        discount: 5,
        tax: 14.25,
        total: 109.25,
        paid: 50,
        method: 'cash',
        note: 'Returned with a full tank',
        contractId: 7,
        plate: 'ABC 1234',
        vehicleTitle: 'Toyota Camry 2023',
        mileage: 84500,
        items: [
          for (var i = 0; i < lines; i++)
            SaleItem(
                name: 'Item ${i + 1} — كرسي أطفال',
                qty: 2,
                price: 10,
                cost: 0,
                kind: i.isEven ? 'rent' : 'daily',
                note: i.isEven ? '3 days' : null),
          SaleItem(name: 'Extra km', qty: 10, price: 0.5, cost: 0, kind: 'km'),
        ],
      );

  bool isPdf(List<int> b) => latin1.decode(b.sublist(0, 5)) == '%PDF-';

  // The receipt paper is unset in tests, so this is the 80 mm roll.
  test('A4 invoice and the receipt build, on both rolls', () async {
    expect(isPdf(await invoiceA4Pdf(sale(3))), isTrue);
    expect(isPdf(await receiptPdf(sale(3))), isTrue);
    expect(isPdf(await receiptPdf(sale(3), copies: 2)), isTrue);
    await app.set('paper', '58');
    expect(isPdf(await receiptPdf(sale(2))), isTrue);
    await app.set('paper', '80');
  });

  test('a line reads item and note; codes', () {
    final t = itemText(SaleItem(name: 'Rent', qty: 3, price: 150, cost: 0, kind: 'rent', note: '3 days'));
    expect(t, contains('Rent'));
    expect(t, contains('3 days'));
    expect(itemText(SaleItem(name: 'GPS', qty: 1, price: 20, cost: 0)), 'GPS');
    expect(contractCode(42), 'RA42');
    expect(invoiceCode(42), 'INV42');
  });

  // 120 lines need several pages: MultiPage throws if a row cannot be placed.
  test('A long A4 invoice builds', () async {
    final many = await invoiceA4Pdf(sale(120));
    expect(isPdf(many), isTrue);
    expect(many.length, greaterThan((await invoiceA4Pdf(sale(3))).length));
  });

  test('ESC/POS raster: black pixels become bits, in bands', () {
    // A 16 x 2 image: the first pixel black, the rest white.
    final rgba = List<int>.filled(16 * 2 * 4, 255);
    rgba[0] = rgba[1] = rgba[2] = 0;
    final out = EscPos.raster(Uint8List.fromList(rgba), 16, 2, 16);
    expect(out.sublist(0, 4), [0x1D, 0x76, 0x30, 0x00]);
    expect(out[4], 2, reason: '2 bytes a row');
    expect(out[6], 2, reason: '2 rows');
    expect(out[8], 0x80, reason: 'first pixel black');
    expect(out.sublist(9).every((b) => b == 0), isTrue);
  });
}

