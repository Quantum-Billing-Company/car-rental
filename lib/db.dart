import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'device.dart';
import 'models.dart';
import 'server/remote_db.dart';

double r2(num v) => (v * 100).roundToDouble() / 100;

/// The expense category the fleet's services and repairs are reported under.
const maintenanceCategory = '@maintenance';

/// All data lives in one SQLite file: on this device, or on the shop's PC
/// when this device is connected to its server (see lib/server/).
class Db {
  Db._();
  static Database? _db;
  static const _name = 'quantum_car_rental.db';

  /// Set at start-up on Windows (lib/windows_data.dart) and in tests; null uses sqflite's folder.
  static String? overridePath;

  static Future<String> path() async => overridePath ?? p.join(await getDatabasesPath(), _name);

  static Future<Database> get db async => _db ??= await _open();

  /// True when the data is on another device's server.
  static bool get remote => Device.isClient;

  static Future<Database> _open() async {
    if (Device.isClient) return RemoteDatabase(Device.serverUrl, Device.serverToken);
    return openDatabase(await path(), version: 1, onCreate: (d, v) async {
      final b = d.batch();
      for (final sql in schema) {
        b.execute(sql);
      }
      await b.commit(noResult: true);
    });
  }

  /// The whole database, version 1.
  static const schema = [
    'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)',
    'CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE)',
    // The price list: extras by the day, fees charged once, and spare parts.
    '''CREATE TABLE products(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, barcode TEXT, category TEXT,
        kind TEXT NOT NULL DEFAULT 'daily', brand TEXT, price REAL NOT NULL DEFAULT 0,
        cost REAL NOT NULL DEFAULT 0, stock REAL NOT NULL DEFAULT 0, unit TEXT, low_stock REAL NOT NULL DEFAULT 0,
        track_stock INTEGER NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1)''',
    'CREATE INDEX idx_products_barcode ON products(barcode)',
    // Customers (C: renters and companies) and suppliers (S).
    '''CREATE TABLE parties(
        id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, name TEXT NOT NULL,
        phone TEXT, email TEXT, address TEXT, note TEXT, balance REAL NOT NULL DEFAULT 0,
        code TEXT, cr_no TEXT, vat_no TEXT, contact TEXT, discount_pct REAL NOT NULL DEFAULT 0,
        id_type TEXT, id_no TEXT, id_expiry TEXT, nationality TEXT, birth_date TEXT,
        licence_no TEXT, licence_expiry TEXT, blocked INTEGER NOT NULL DEFAULT 0)''',
    'CREATE INDEX idx_parties_kind ON parties(kind, name)',
    'CREATE INDEX idx_parties_phone ON parties(phone)',
    'CREATE INDEX idx_parties_id_no ON parties(id_no)',
    // The fleet.
    '''CREATE TABLE vehicles(
        id INTEGER PRIMARY KEY AUTOINCREMENT, plate TEXT NOT NULL, plate_key TEXT,
        vin TEXT, make TEXT, model TEXT, year INTEGER, color TEXT, category TEXT NOT NULL DEFAULT 'economy',
        transmission TEXT NOT NULL DEFAULT 'auto', seats INTEGER NOT NULL DEFAULT 5, fuel TEXT,
        tank REAL NOT NULL DEFAULT 50, mileage INTEGER NOT NULL DEFAULT 0,
        rate_day REAL NOT NULL DEFAULT 0, rate_week REAL NOT NULL DEFAULT 0, rate_month REAL NOT NULL DEFAULT 0,
        km_day INTEGER NOT NULL DEFAULT 0, extra_km REAL NOT NULL DEFAULT 0, deposit REAL NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'available', branch TEXT, ins_expiry TEXT, reg_expiry TEXT, insp_expiry TEXT,
        next_km INTEGER, next_date TEXT, purchase_price REAL NOT NULL DEFAULT 0, note TEXT,
        active INTEGER NOT NULL DEFAULT 1)''',
    'CREATE INDEX idx_vehicles_plate ON vehicles(plate_key)',
    // Rental contracts: reservations, cars out, returned and cancelled.
    '''CREATE TABLE contracts(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'open',
        party_id INTEGER, vehicle_id INTEGER, driver2 TEXT, driver2_licence TEXT, staff_id INTEGER,
        branch_out TEXT, branch_in TEXT, out_at TEXT NOT NULL, due_at TEXT NOT NULL, returned_at TEXT,
        km_out INTEGER NOT NULL DEFAULT 0, km_in INTEGER, fuel_out INTEGER NOT NULL DEFAULT 8, fuel_in INTEGER,
        damage_out TEXT, damage_in TEXT, notes_out TEXT, notes_in TEXT, photos_out TEXT, photos_in TEXT,
        rate_day REAL NOT NULL DEFAULT 0, rate_week REAL NOT NULL DEFAULT 0, rate_month REAL NOT NULL DEFAULT 0,
        km_day INTEGER NOT NULL DEFAULT 0, extra_km REAL NOT NULL DEFAULT 0,
        deposit REAL NOT NULL DEFAULT 0, deposit_method TEXT, deposit_used REAL NOT NULL DEFAULT 0,
        deposit_returned REAL NOT NULL DEFAULT 0,
        discount_pct REAL NOT NULL DEFAULT 0, sale_id INTEGER, note TEXT)''',
    'CREATE INDEX idx_contracts_status ON contracts(status, due_at)',
    'CREATE INDEX idx_contracts_vehicle ON contracts(vehicle_id, out_at)',
    'CREATE INDEX idx_contracts_party ON contracts(party_id)',
    '''CREATE TABLE contract_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, contract_id INTEGER NOT NULL, product_id INTEGER,
        name TEXT NOT NULL, kind TEXT NOT NULL DEFAULT 'daily', qty REAL NOT NULL, price REAL NOT NULL,
        cost REAL NOT NULL DEFAULT 0, note TEXT)''',
    'CREATE INDEX idx_contract_items ON contract_items(contract_id)',
    // Invoices: a contract's bill on return, or another sale.
    '''CREATE TABLE sales(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER,
        subtotal REAL NOT NULL, discount REAL NOT NULL DEFAULT 0, tax REAL NOT NULL DEFAULT 0,
        total REAL NOT NULL, paid REAL NOT NULL, method TEXT, note TEXT,
        voided INTEGER NOT NULL DEFAULT 0, service REAL NOT NULL DEFAULT 0, staff_id INTEGER,
        contract_id INTEGER, vehicle_id INTEGER, mileage INTEGER NOT NULL DEFAULT 0)''',
    'CREATE INDEX idx_sales_date ON sales(date)',
    'CREATE INDEX idx_sales_party ON sales(party_id)',
    'CREATE INDEX idx_sales_vehicle ON sales(vehicle_id)',
    '''CREATE TABLE sale_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, sale_id INTEGER NOT NULL, product_id INTEGER,
        name TEXT NOT NULL, qty REAL NOT NULL, price REAL NOT NULL, cost REAL NOT NULL,
        kind TEXT, note TEXT, staff_id INTEGER, commission_pct REAL NOT NULL DEFAULT 0)''',
    'CREATE INDEX idx_items_sale ON sale_items(sale_id)',
    // Signed ZATCA documents: the invoice (388) of a sale, and the credit
    // note (381) issued when a signed sale is voided.
    '''CREATE TABLE zatca_docs(
        id INTEGER PRIMARY KEY AUTOINCREMENT, sale_id INTEGER NOT NULL, type TEXT NOT NULL,
        uuid TEXT NOT NULL, icv INTEGER NOT NULL, hash TEXT NOT NULL, qr TEXT NOT NULL,
        xml TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'pending', message TEXT, created TEXT NOT NULL)''',
    '''CREATE TABLE staff(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT,
        commission REAL NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1,
        role TEXT NOT NULL DEFAULT 'agent', salary REAL NOT NULL DEFAULT 0,
        days TEXT, hours_from TEXT, hours_to TEXT)''',
    // Drivers' trips: deliveries, collections, transfers and workshop runs.
    '''CREATE TABLE appointments(
        id INTEGER PRIMARY KEY AUTOINCREMENT, start TEXT NOT NULL, minutes INTEGER NOT NULL DEFAULT 60,
        party_id INTEGER, name TEXT NOT NULL, phone TEXT, email TEXT, address TEXT, staff_id INTEGER,
        vehicle_id INTEGER, contract_id INTEGER, status TEXT NOT NULL DEFAULT 'booked', note TEXT,
        reminded INTEGER NOT NULL DEFAULT 0, kind TEXT NOT NULL DEFAULT 'delivery')''',
    'CREATE INDEX idx_appointments_start ON appointments(start)',
    // Traffic fines and tolls, matched to the contract the car was on.
    '''CREATE TABLE fines(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, vehicle_id INTEGER, contract_id INTEGER,
        party_id INTEGER, number TEXT, description TEXT, place TEXT, amount REAL NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'open', note TEXT)''',
    'CREATE INDEX idx_fines_vehicle ON fines(vehicle_id, date)',
    // Services and repairs of fleet cars.
    '''CREATE TABLE maintenance(
        id INTEGER PRIMARY KEY AUTOINCREMENT, vehicle_id INTEGER NOT NULL, date TEXT NOT NULL,
        km INTEGER NOT NULL DEFAULT 0, kind TEXT NOT NULL DEFAULT 'service', cost REAL NOT NULL DEFAULT 0,
        garage TEXT, note TEXT, done INTEGER NOT NULL DEFAULT 1, done_at TEXT)''',
    'CREATE INDEX idx_maintenance_vehicle ON maintenance(vehicle_id, date)',
    // Seasons with higher or lower prices.
    '''CREATE TABLE seasons(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, date_from TEXT NOT NULL,
        date_to TEXT NOT NULL, pct REAL NOT NULL DEFAULT 0)''',
    '''CREATE TABLE purchases(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER,
        total REAL NOT NULL, paid REAL NOT NULL, note TEXT)''',
    '''CREATE TABLE purchase_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, purchase_id INTEGER NOT NULL, product_id INTEGER,
        name TEXT NOT NULL, qty REAL NOT NULL, cost REAL NOT NULL)''',
    '''CREATE TABLE expenses(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, category TEXT,
        amount REAL NOT NULL, note TEXT)''',
    // Money received from (or paid to) a party. sale_id: paid on that
    // invoice after it was made. kind: payment, topup / bonus for prepaid
    // credit, or charge (a fine or other amount put on the customer's account).
    '''CREATE TABLE payments(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER NOT NULL,
        amount REAL NOT NULL, note TEXT, sale_id INTEGER, method TEXT, kind TEXT NOT NULL DEFAULT 'payment')''',
  ];

  static Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  /// Opens the database again, e.g. after connecting to a server.
  static Future<void> reopen() async {
    await close();
    await db;
  }

  /// Replaces the database with [file] (a backup). Returns false if it is not one.
  static Future<bool> restore(String file) async {
    try {
      final test = await openReadOnlyDatabase(file);
      final t = await test.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name IN ('sales','sale_items','products','parties','contracts','vehicles')");
      final cols = await test.rawQuery('PRAGMA table_info(contracts)');
      await test.close();
      if (t.length < 6 || !cols.any((c) => c['name'] == 'km_out')) return false;
    } catch (_) {
      return false;
    }
    await close();
    await File(file).copy(await path());
    return true;
  }

  // ---------- settings ----------
  static Future<Map<String, String>> settings() async {
    final rows = await (await db).query('settings');
    return {for (final r in rows) r['key'] as String: (r['value'] ?? '') as String};
  }

  static Future<void> setSetting(String key, String value) async {
    await (await db).insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---------- categories ----------
  static Future<List<String>> categories() async {
    final rows = await (await db).query('categories', orderBy: 'id');
    return rows.map((r) => r['name'] as String).toList();
  }

  static Future<void> addCategory(String name) async {
    await (await db).insert('categories', {'name': name}, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  static Future<void> deleteCategory(String name) async {
    await (await db).delete('categories', where: 'name=?', whereArgs: [name]);
  }

  // ---------- products ----------
  /// The price list. [kind]: daily, once or part only; [supplies] true:
  /// stock items only.
  static Future<List<Product>> products(
      {String q = '', String? category, bool lowOnly = false, bool? supplies, String? kind}) async {
    final where = <String>['active=1'];
    final args = <Object?>[];
    if (q.isNotEmpty) {
      where.add('(name LIKE ? OR barcode LIKE ? OR brand LIKE ?)');
      args.addAll(['%$q%', '$q%', '%$q%']);
    }
    if (category != null) {
      where.add('category=?');
      args.add(category);
    }
    if (kind != null) {
      where.add('kind=?');
      args.add(kind);
    }
    if (supplies != null) where.add('track_stock=${supplies ? 1 : 0}');
    if (lowOnly) where.add('track_stock=1 AND stock<=low_stock');
    final rows = await (await db).query('products', where: where.join(' AND '), whereArgs: args, orderBy: 'id');
    return rows.map(Product.fromMap).toList();
  }

  static Future<Product?> productByBarcode(String code) async {
    final rows = await (await db).query('products', where: 'barcode=? AND active=1', whereArgs: [code], limit: 1);
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  /// Ticks when products change outside the products screen.
  static final productsChanged = ValueNotifier<int>(0);

  static Future<void> saveProduct(Product pr) async {
    final d = await db;
    if (pr.id == null) {
      pr.id = await d.insert('products', pr.toMap());
    } else {
      await d.update('products', pr.toMap(), where: 'id=?', whereArgs: [pr.id]);
    }
    if ((pr.category ?? '').isNotEmpty) await addCategory(pr.category!);
  }

  /// Products are hidden, not deleted, so old invoices keep their lines.
  static Future<void> deleteProduct(int id) async {
    await (await db).update('products', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  static Future<void> adjustStock(int id, double delta) async {
    await (await db).rawUpdate('UPDATE products SET stock=stock+? WHERE id=?', [delta, id]);
  }

  // ---------- parties (customers, suppliers) ----------
  /// Customers are found by name, phone, customer number, ID, licence, CR or VAT number.
  static Future<List<Party>> parties(String kind, {String q = '', int limit = 500}) async {
    final rows = await (await db).rawQuery(
        'SELECT * FROM parties WHERE kind=?'
        '${q.isEmpty ? '' : ' AND (name LIKE ? OR phone LIKE ? OR code=? OR id_no LIKE ? OR licence_no LIKE ? OR cr_no LIKE ? OR vat_no LIKE ?)'}'
        ' ORDER BY name LIMIT $limit',
        q.isEmpty ? [kind] : [kind, '%$q%', '%$q%', q, '$q%', '$q%', '$q%', '$q%']);
    return rows.map(Party.fromMap).toList();
  }

  static Future<Party?> party(int id) async {
    final rows = await (await db).query('parties', where: 'id=?', whereArgs: [id]);
    return rows.isEmpty ? null : Party.fromMap(rows.first);
  }

  /// A customer with this phone number (digits compared), if any.
  static Future<Party?> customerByPhone(String phone, {int? except}) async {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 6) return null;
    final tail = digits.substring(digits.length - 9 < 0 ? 0 : digits.length - 9);
    final rows = await (await db).query('parties',
        where: "kind='C' AND phone LIKE ? AND id<>?", whereArgs: ['%$tail', except ?? -1], limit: 1);
    return rows.isEmpty ? null : Party.fromMap(rows.first);
  }

  /// A customer with this ID number, if any.
  static Future<Party?> customerByIdNo(String idNo, {int? except}) async {
    final v = idNo.trim();
    if (v.length < 4) return null;
    final rows = await (await db).query('parties',
        where: "kind='C' AND id_no=? AND id<>?", whereArgs: [v, except ?? -1], limit: 1);
    return rows.isEmpty ? null : Party.fromMap(rows.first);
  }

  /// The next customer number: one more than the largest so far.
  static Future<String> nextClientNo() async {
    final r = (await (await db).rawQuery(
            "SELECT MAX(CAST(code AS INTEGER)) m FROM parties WHERE kind='C' AND code GLOB '[0-9]*'"))
        .first;
    return '${((r['m'] as num?)?.toInt() ?? 0) + 1}';
  }

  static Future<int> saveParty(Party pa) async {
    final d = await db;
    if (pa.isClient && (pa.code ?? '').trim().isEmpty) pa.code = await nextClientNo();
    final m = pa.toMap()..remove('balance');
    if (pa.id == null) return pa.id = await d.insert('parties', m);
    await d.update('parties', m, where: 'id=?', whereArgs: [pa.id]);
    return pa.id!;
  }

  /// Deletes a party with no balance and nothing recorded against it.
  static Future<bool> deleteParty(int id) async {
    final d = await db;
    final p = await party(id);
    if (p == null) return true;
    if (p.balance.abs() > 0.004) return false;
    for (final t in ['sales', 'purchases', 'payments', 'contracts', 'fines']) {
      final n = await d.rawQuery('SELECT 1 FROM $t WHERE party_id=? LIMIT 1', [id]);
      if (n.isNotEmpty) return false;
    }
    await d.delete('parties', where: 'id=?', whereArgs: [id]);
    return true;
  }

  /// A payment on account. Positive balance = the customer owes us / we owe
  /// a supplier.
  static Future<void> addPayment(int partyId, double amount, String note, {String method = 'cash'}) async {
    final d = await db;
    await d.transaction((t) async {
      await t.insert('payments', {
        'date': DateTime.now().toIso8601String(),
        'party_id': partyId,
        'amount': amount,
        'note': note,
        'method': method,
      });
      await t.rawUpdate('UPDATE parties SET balance=balance-? WHERE id=?', [amount, partyId]);
    });
  }

  /// Prepaid credit: the customer pays [amount] and gets [bonus] on top
  /// (e.g. pay 100, get 120 to spend). Their balance goes down by both.
  static Future<void> topUp(int partyId, double amount, double bonus, {String method = 'cash'}) async {
    final d = await db;
    final now = DateTime.now().toIso8601String();
    await d.transaction((t) async {
      await t.insert('payments',
          {'date': now, 'party_id': partyId, 'amount': amount, 'note': '', 'method': method, 'kind': 'topup'});
      if (bonus > 0) {
        await t.insert('payments',
            {'date': now, 'party_id': partyId, 'amount': bonus, 'note': '', 'method': 'bonus', 'kind': 'bonus'});
      }
      await t.rawUpdate('UPDATE parties SET balance=balance-? WHERE id=?', [amount + bonus, partyId]);
    });
  }

  /// A customer's or supplier's documents and payments, newest first.
  static Future<List<Map<String, Object?>>> partyLedger(Party pa) async {
    final d = await db;
    final docs = pa.kind == 'C'
        ? await d.rawQuery(
            "SELECT 'sale' AS type, id, date, total AS amount, paid, method, NULL AS note FROM sales WHERE party_id=? AND voided=0",
            [pa.id])
        : await d.rawQuery(
            "SELECT 'purchase' AS type, id, date, total AS amount, paid FROM purchases WHERE party_id=?", [pa.id]);
    // Payments taken on an invoice are in that invoice's paid.
    final pays = await d.rawQuery(
        "SELECT kind AS type, id, date, amount, note, method FROM payments WHERE party_id=? AND sale_id IS NULL",
        [pa.id]);
    final all = [...docs, ...pays];
    all.sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    return all;
  }

  // ---------- invoices (sales) ----------
  /// What an invoice adds to its customer's balance: the unpaid part, and
  /// what was paid from prepaid credit (the credit is spent).
  static double _balanceEffect(Sale s) => r2(s.due + (s.method == 'wallet' ? s.paid : 0));

  /// Saves an invoice: parts leave stock, the customer's balance takes what
  /// is unpaid, and a contract it bills is linked to it, with the car's
  /// odometer brought up to date.
  static Future<int> saveSale(Sale s) async {
    final d = await db;
    final id = await d.transaction((t) async {
      final id = await t.insert('sales', s.toMap()..remove('id'));
      for (final it in s.items) {
        await t.insert('sale_items', {...it.toMap(), 'sale_id': id});
        if (it.productId != null) {
          await t.rawUpdate(
              'UPDATE products SET stock=stock-? WHERE id=? AND track_stock=1', [it.qty, it.productId]);
        }
      }
      final effect = _balanceEffect(s);
      if (s.partyId != null && effect != 0) {
        await t.rawUpdate('UPDATE parties SET balance=balance+? WHERE id=?', [effect, s.partyId]);
      }
      if (s.contractId != null) await t.update('contracts', {'sale_id': id}, where: 'id=?', whereArgs: [s.contractId]);
      if (s.vehicleId != null && s.mileage > 0) {
        await t.rawUpdate('UPDATE vehicles SET mileage=? WHERE id=? AND mileage<?', [s.mileage, s.vehicleId, s.mileage]);
      }
      return id;
    });
    contractsChanged.value++;
    return id;
  }

  /// Voids an invoice: returns its parts to stock, reverses its effect on the
  /// customer's balance, and frees its contract to be invoiced again.
  static Future<void> voidSale(int id) async {
    final d = await db;
    final s = await sale(id);
    if (s == null || s.voided) return;
    final effect = await _currentEffect(s);
    await d.transaction((t) async {
      await t.update('sales', {'voided': 1}, where: 'id=?', whereArgs: [id]);
      for (final it in s.items) {
        if (it.productId != null) {
          await t.rawUpdate(
              'UPDATE products SET stock=stock+? WHERE id=? AND track_stock=1', [it.qty, it.productId]);
        }
      }
      if (s.partyId != null && effect != 0) {
        await t.rawUpdate('UPDATE parties SET balance=balance-? WHERE id=?', [effect, s.partyId]);
      }
      await t.update('contracts', {'sale_id': null}, where: 'sale_id=?', whereArgs: [id]);
    });
    contractsChanged.value++;
  }

  /// The sale's whole effect on the balance so far, with its later payments.
  static Future<double> _currentEffect(Sale s) async {
    final rows = await (await db).rawQuery(
        "SELECT SUM(amount) a FROM payments WHERE sale_id=? AND method='wallet'", [s.id]);
    final fromWallet = (rows.first['a'] as num?)?.toDouble() ?? 0;
    return r2(s.due + (s.method == 'wallet' ? s.paid : fromWallet));
  }

  /// Takes a payment on invoice [id] after it was made. Paid from prepaid
  /// credit ([method] wallet), the customer's balance is unchanged: the debt
  /// and the credit cancel out.
  static Future<void> payInvoice(int id, double amount, String method) async {
    final s = await sale(id);
    if (s == null || amount <= 0) return;
    final pay = r2(amount > s.due ? s.due : amount);
    if (pay <= 0) return;
    final d = await db;
    await d.transaction((t) async {
      await t.rawUpdate('UPDATE sales SET paid=paid+? WHERE id=?', [pay, id]);
      await t.insert('payments', {
        'date': DateTime.now().toIso8601String(),
        'party_id': s.partyId ?? 0,
        'amount': pay,
        'note': '#${s.ticket}',
        'sale_id': id,
        'method': method,
      });
      if (s.partyId != null && method != 'wallet') {
        await t.rawUpdate('UPDATE parties SET balance=balance-? WHERE id=?', [pay, s.partyId]);
      }
    });
    contractsChanged.value++;
  }

  static Future<Sale?> sale(int id) async {
    final d = await db;
    final rows = await d.rawQuery('${_saleSelect}WHERE s.id=?', [id]);
    if (rows.isEmpty) return null;
    final items = await d.rawQuery(
        'SELECT i.*, st.name AS staff_name FROM sale_items i LEFT JOIN staff st ON st.id=i.staff_id '
        'WHERE i.sale_id=? ORDER BY i.id',
        [id]);
    return Sale.fromMap(rows.first, items.map(SaleItem.fromMap).toList());
  }

  static const _saleSelect = 'SELECT s.*, p.name AS party_name, p.phone AS party_phone, st.name AS staff_name, '
      'v.plate, v.make, v.model, v.year '
      'FROM sales s LEFT JOIN parties p ON p.id=s.party_id LEFT JOIN staff st ON st.id=s.staff_id '
      'LEFT JOIN vehicles v ON v.id=s.vehicle_id ';

  static Future<List<Sale>> sales(DateTime from, DateTime to, {int? partyId, int? vehicleId}) async {
    final rows = await (await db).rawQuery(
        '${_saleSelect}WHERE s.date>=? AND s.date<?${partyId == null ? '' : ' AND s.party_id=$partyId'}'
        '${vehicleId == null ? '' : ' AND s.vehicle_id=$vehicleId'}'
        ' ORDER BY s.date DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map((r) => Sale.fromMap(r, const [])).toList();
  }

  /// A customer's invoices, newest first.
  static Future<List<Sale>> clientSales(int partyId) => sales(DateTime(2000), _tomorrow, partyId: partyId);

  static DateTime get _tomorrow => DateTime.now().add(const Duration(days: 1));

  /// SQL for a sale line's net value (sale_items i JOIN sales s): after the
  /// invoice discount, with its share of the service charge, without tax.
  static const netLine = 'i.qty*i.price'
      ' * (CASE WHEN s.subtotal>0 THEN (s.subtotal-s.discount)/s.subtotal ELSE 1 END)'
      ' * (CASE WHEN (s.subtotal-s.discount+s.service)>0'
      ' THEN (s.total-s.tax)/(s.subtotal-s.discount+s.service) ELSE 1 END)';

  // ---------- the fleet ----------
  /// Each car with its current contract: the one out, else the next reservation.
  static const _vehicleSelect = 'SELECT v.*, c.id AS c_id, c.status AS c_status, c.due_at AS c_due, p.name AS c_party '
      'FROM vehicles v LEFT JOIN contracts c ON c.id=(SELECT x.id FROM contracts x WHERE x.vehicle_id=v.id '
      "AND x.status IN ('open','reserved') ORDER BY CASE x.status WHEN 'open' THEN 0 ELSE 1 END, x.out_at LIMIT 1) "
      'LEFT JOIN parties p ON p.id=c.party_id ';

  /// Cars found by plate, VIN, make, model or category; [state]: available,
  /// rented, reserved, maintenance or out; [attention]: papers expiring or service due.
  static Future<List<Vehicle>> vehicles({String q = '', String? state, bool attention = false, int limit = 500}) async {
    final where = <String>['v.active=1'];
    final args = <Object?>[];
    if (q.isNotEmpty) {
      where.add('(v.plate_key LIKE ? OR v.vin LIKE ? OR v.make LIKE ? OR v.model LIKE ? OR v.category LIKE ? OR v.color LIKE ?)');
      args.addAll(['%${Vehicle.plateKey(q)}%', '%${q.toUpperCase()}%', '%$q%', '%$q%', '%$q%', '%$q%']);
    }
    final rows = await (await db).rawQuery(
        '${_vehicleSelect}WHERE ${where.join(' AND ')} ORDER BY v.plate_key LIMIT $limit', args);
    var list = rows.map(Vehicle.fromMap).toList();
    if (state != null) list = list.where((v) => v.state == state).toList();
    if (attention) list = list.where((v) => v.needsAttention).toList();
    return list;
  }

  static Future<Vehicle?> vehicle(int? id) async {
    if (id == null) return null;
    final rows = await (await db).rawQuery('${_vehicleSelect}WHERE v.id=?', [id]);
    return rows.isEmpty ? null : Vehicle.fromMap(rows.first);
  }

  /// The car with this plate, if any (spaces and dashes ignored).
  static Future<Vehicle?> vehicleByPlate(String plate, {int? except}) async {
    final key = Vehicle.plateKey(plate);
    if (key.isEmpty) return null;
    final rows = await (await db).rawQuery(
        '${_vehicleSelect}WHERE v.active=1 AND v.plate_key=? AND v.id<>? LIMIT 1', [key, except ?? -1]);
    return rows.isEmpty ? null : Vehicle.fromMap(rows.first);
  }

  static Future<int> saveVehicle(Vehicle v) async {
    final d = await db;
    if (v.id == null) {
      v.id = await d.insert('vehicles', v.toMap());
    } else {
      await d.update('vehicles', v.toMap(), where: 'id=?', whereArgs: [v.id]);
    }
    contractsChanged.value++;
    return v.id!;
  }

  static Future<void> setVehicle(int id, Map<String, Object?> values) async {
    await (await db).update('vehicles', values, where: 'id=?', whereArgs: [id]);
    contractsChanged.value++;
  }

  /// Cars are hidden, not deleted, so their history stays.
  static Future<void> deleteVehicle(int id) async {
    await (await db).update('vehicles', {'active': 0}, where: 'id=?', whereArgs: [id]);
    contractsChanged.value++;
  }

  /// A car's figures: contracts, days rented, revenue (without tax) and
  /// maintenance cost, from [from] (all time when null).
  static Future<({int contracts, double days, double revenue, double maintenance})> vehicleStats(int id,
      {DateTime? from, DateTime? to}) async {
    final d = await db;
    final f = (from ?? DateTime(2000)).toIso8601String();
    final t = (to ?? DateTime.now().add(const Duration(days: 1))).toIso8601String();
    final c = (await d.rawQuery(
            "SELECT COUNT(*) n, SUM(julianday(COALESCE(returned_at, ?)) - julianday(out_at)) dd FROM contracts "
            "WHERE vehicle_id=? AND status IN ('open','closed') AND out_at>=? AND out_at<?",
            [DateTime.now().toIso8601String(), id, f, t]))
        .first;
    final s = (await d.rawQuery(
            'SELECT SUM(total-tax) r FROM sales WHERE vehicle_id=? AND voided=0 AND date>=? AND date<?', [id, f, t]))
        .first;
    final m = (await d.rawQuery('SELECT SUM(cost) c FROM maintenance WHERE vehicle_id=? AND date>=? AND date<?', [id, f, t]))
        .first;
    double n(Object? v) => (v as num?)?.toDouble() ?? 0;
    return (contracts: (c['n'] as int?) ?? 0, days: n(c['dd']), revenue: r2(n(s['r'])), maintenance: r2(n(m['c'])));
  }

  // ---------- contracts ----------
  static const _contractSelect = 'SELECT c.*, p.name AS party_name, p.phone AS party_phone, st.name AS staff_name, '
      'v.plate, v.make, v.model, v.year FROM contracts c '
      'LEFT JOIN parties p ON p.id=c.party_id LEFT JOIN staff st ON st.id=c.staff_id '
      'LEFT JOIN vehicles v ON v.id=c.vehicle_id ';

  /// Ticks when contracts, cars or invoices change outside the screen showing them.
  static final contractsChanged = ValueNotifier<int>(0);

  /// Saves a contract with its extras (the extras are replaced). A car going
  /// out takes the contract's odometer and branch.
  static Future<int> saveContract(Contract c) async {
    final d = await db;
    final id = await d.transaction((t) async {
      final int id;
      if (c.id == null) {
        id = await t.insert('contracts', c.toMap());
      } else {
        id = c.id!;
        await t.update('contracts', c.toMap(), where: 'id=?', whereArgs: [id]);
        await t.delete('contract_items', where: 'contract_id=?', whereArgs: [id]);
      }
      for (final it in c.items) {
        it.id = await t.insert('contract_items', {...it.toMap(), 'contract_id': id});
      }
      if (c.open && c.vehicleId != null && c.kmOut > 0) {
        await t.rawUpdate('UPDATE vehicles SET mileage=? WHERE id=? AND mileage<?', [c.kmOut, c.vehicleId, c.kmOut]);
      }
      return id;
    });
    c.id = id;
    contractsChanged.value++;
    return id;
  }

  static Future<Contract?> contract(int? id) async {
    if (id == null) return null;
    final d = await db;
    final rows = await d.rawQuery('${_contractSelect}WHERE c.id=?', [id]);
    if (rows.isEmpty) return null;
    final items = await d.query('contract_items', where: 'contract_id=?', whereArgs: [id], orderBy: 'id');
    return Contract.fromMap(rows.first, items.map(ContractItem.fromMap).toList());
  }

  /// Contracts in [statuses] (reserved and open when null), found by number,
  /// plate, customer name, phone or ID number. Live ones come soonest due
  /// first; closed ones newest first.
  static Future<List<Contract>> contracts(
      {List<String>? statuses, String q = '', int? partyId, int? vehicleId, int limit = 300}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (statuses != null) {
      where.add('c.status IN (${List.filled(statuses.length, '?').join(',')})');
      args.addAll(statuses);
    } else if (partyId == null && vehicleId == null) {
      where.add("c.status IN ('reserved','open')");
    }
    if (partyId != null) {
      where.add('c.party_id=?');
      args.add(partyId);
    }
    if (vehicleId != null) {
      where.add('c.vehicle_id=?');
      args.add(vehicleId);
    }
    if (q.isNotEmpty) {
      final n = int.tryParse(q.replaceAll(RegExp(r'^[#A-Za-z]+'), ''));
      where.add('(c.id=? OR v.plate_key LIKE ? OR p.name LIKE ? OR p.phone LIKE ? OR p.id_no LIKE ?)');
      args.addAll([n ?? -1, '%${Vehicle.plateKey(q)}%', '%$q%', '%$q%', '$q%']);
    }
    final rows = await (await db).rawQuery(
        '$_contractSelect${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} '}'
        "ORDER BY CASE WHEN c.status IN ('reserved','open') THEN 0 ELSE 1 END, "
        "CASE WHEN c.status='open' THEN c.due_at WHEN c.status='reserved' THEN c.out_at END, "
        'COALESCE(c.returned_at, c.date) DESC, c.id DESC LIMIT $limit',
        args);
    return rows.map((r) => Contract.fromMap(r)).toList();
  }

  /// The contract with this code ("RA42", "#42", "00042"), or the open
  /// contract of the car with this plate.
  static Future<Contract?> contractByCode(String code) async {
    final c = code.trim().toUpperCase();
    final n = int.tryParse(c.replaceAll(RegExp(r'^(RA|#)'), '').split('-').first);
    if (n != null) return contract(n);
    final v = await vehicleByPlate(c);
    if (v?.contractId == null) return null;
    return contract(v!.contractId);
  }

  static Future<void> setContract(int id, Map<String, Object?> values) async {
    await (await db).update('contracts', values, where: 'id=?', whereArgs: [id]);
    contractsChanged.value++;
  }

  /// Another reservation or rental of the same car that overlaps
  /// [from]..[to]. A car still out counts until it is back, even if late.
  static Future<Contract?> clashFor(int vehicleId, DateTime from, DateTime to, {int? except}) async {
    final now = DateTime.now();
    final rows = await (await db).rawQuery(
        "${_contractSelect}WHERE c.vehicle_id=? AND c.status IN ('reserved','open') AND c.id<>? AND c.out_at<?",
        [vehicleId, except ?? -1, to.toIso8601String()]);
    for (final r in rows) {
      final o = Contract.fromMap(r);
      final end = o.open && o.dueAt.isBefore(now) ? now : o.dueAt;
      if (end.isAfter(from)) return o;
    }
    return null;
  }

  /// Contracts (live and closed) that touch [from]..[to], for the calendar.
  static Future<List<Contract>> contractsBetween(DateTime from, DateTime to) async {
    final rows = await (await db).rawQuery(
        "${_contractSelect}WHERE c.status IN ('reserved','open','closed') AND c.out_at<? "
        "AND (CASE WHEN c.status='closed' THEN c.returned_at WHEN c.status='open' AND c.due_at<? THEN ? ELSE c.due_at END)>? "
        'ORDER BY c.out_at',
        [to.toIso8601String(), DateTime.now().toIso8601String(), DateTime.now().toIso8601String(), from.toIso8601String()]);
    return rows.map((r) => Contract.fromMap(r)).toList();
  }

  /// A reservation's car goes out: the odometer, fuel and condition now.
  static Future<void> startContract(Contract c) async {
    c.status = 'open';
    await saveContract(c);
  }

  /// The car comes back: the contract is closed with the odometer, fuel and
  /// condition on return; the car takes the odometer and the return branch.
  /// The invoice is made next ([saveSale] links it).
  static Future<void> returnContract(Contract c) async {
    c.status = 'closed';
    c.returnedAt ??= DateTime.now();
    await saveContract(c);
    final km = c.kmIn ?? 0;
    final d = await db;
    if (c.vehicleId != null) {
      if (km > 0) await d.rawUpdate('UPDATE vehicles SET mileage=? WHERE id=? AND mileage<?', [km, c.vehicleId, km]);
      if ((c.branchIn ?? '').isNotEmpty) {
        await d.update('vehicles', {'branch': c.branchIn}, where: 'id=?', whereArgs: [c.vehicleId]);
      }
    }
    await d.update('appointments', {'status': 'done'},
        where: "contract_id=? AND kind='collection' AND status IN ('booked','confirmed')", whereArgs: [c.id]);
    contractsChanged.value++;
  }

  /// Cancels a reservation or a contract that has no live invoice.
  static Future<bool> cancelContract(int id) async {
    final c = await contract(id);
    if (c == null) return true;
    if (c.saleId != null) return false;
    final d = await db;
    await d.update('contracts', {'status': 'cancelled'}, where: 'id=?', whereArgs: [id]);
    await d.update('appointments', {'status': 'cancelled'},
        where: "contract_id=? AND status IN ('booked','confirmed')", whereArgs: [id]);
    contractsChanged.value++;
    return true;
  }

  /// Gives back [amount] of a contract's deposit.
  static Future<void> returnDeposit(int id, double amount) async {
    await (await db).rawUpdate('UPDATE contracts SET deposit_returned=deposit_returned+? WHERE id=?', [amount, id]);
    contractsChanged.value++;
  }

  /// Pays [amount] of contract [id]'s invoice from the deposit held.
  static Future<void> payFromDeposit(int id, double amount) async {
    final c = await contract(id);
    if (c?.saleId == null || amount <= 0) return;
    final s = await sale(c!.saleId!);
    if (s == null) return;
    final pay = r2([amount, c.depositHeld, s.due].reduce((a, b) => a < b ? a : b));
    if (pay <= 0) return;
    await payInvoice(s.id!, pay, 'deposit');
    await (await db).rawUpdate('UPDATE contracts SET deposit_used=deposit_used+? WHERE id=?', [pay, id]);
    contractsChanged.value++;
  }

  /// Deposits still held, on open contracts and on returned ones not settled yet.
  static Future<double> depositsHeld() async {
    final r = (await (await db).rawQuery(
            "SELECT SUM(deposit-deposit_used-deposit_returned) t FROM contracts WHERE status IN ('open','closed') "
            'AND deposit>deposit_used+deposit_returned'))
        .first;
    return r2((r['t'] as num?)?.toDouble() ?? 0);
  }

  /// The home screen's counts and today's figures.
  static Future<BoardCounts> board() async {
    final d = await db;
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day).toIso8601String();
    final to = DateTime(now.year, now.month, now.day + 1).toIso8601String();
    final cars = await vehicles();
    int count(String s) => cars.where((v) => v.state == s).length;
    final overdue = (await d.rawQuery("SELECT COUNT(*) c FROM contracts WHERE status='open' AND due_at<?",
            [now.toIso8601String()]))
        .first['c'] as int? ?? 0;
    final dueToday = (await d.rawQuery("SELECT COUNT(*) c FROM contracts WHERE status='open' AND due_at>=? AND due_at<?",
            [now.toIso8601String(), to]))
        .first['c'] as int? ?? 0;
    final pickups = (await d.rawQuery("SELECT COUNT(*) c FROM contracts WHERE status='reserved' AND out_at<?", [to]))
        .first['c'] as int? ?? 0;
    final rev = (await d.rawQuery('SELECT SUM(total) t FROM sales WHERE voided=0 AND date>=? AND date<?', [from, to]))
        .first['t'];
    return BoardCounts(
      available: count('available'),
      rented: count('rented'),
      reserved: count('reserved'),
      maintenance: count('maintenance'),
      fleet: cars.where((v) => v.status != 'out').length,
      dueToday: dueToday,
      overdue: overdue,
      pickupsToday: pickups,
      alerts: cars.where((v) => v.needsAttention).length,
      revenueToday: (rev as num?)?.toDouble() ?? 0,
    );
  }

  // ---------- fines ----------
  static const _fineSelect = 'SELECT f.*, v.plate, p.name AS party_name FROM fines f '
      'LEFT JOIN vehicles v ON v.id=f.vehicle_id LEFT JOIN parties p ON p.id=f.party_id ';

  /// The contract a car was on at [at]: out, or returned after it.
  static Future<Contract?> contractAt(int vehicleId, DateTime at) async {
    final rows = await (await db).rawQuery(
        "${_contractSelect}WHERE c.vehicle_id=? AND c.status IN ('open','closed') AND c.out_at<=? "
        "AND (c.returned_at IS NULL OR c.returned_at>=?) ORDER BY c.out_at DESC LIMIT 1",
        [vehicleId, at.toIso8601String(), at.toIso8601String()]);
    return rows.isEmpty ? null : Contract.fromMap(rows.first);
  }

  /// Saves a fine; a new one is matched to the contract and renter the car
  /// was with at that time, unless they are already set.
  static Future<int> saveFine(Fine f) async {
    final d = await db;
    if (f.contractId == null && f.vehicleId != null) {
      final c = await contractAt(f.vehicleId!, f.date);
      if (c != null) {
        f.contractId = c.id;
        f.partyId ??= c.partyId;
      }
    }
    if (f.id == null) {
      f.id = await d.insert('fines', f.toMap());
    } else {
      await d.update('fines', f.toMap(), where: 'id=?', whereArgs: [f.id]);
    }
    return f.id!;
  }

  static Future<Fine?> fine(int id) async {
    final rows = await (await db).rawQuery('${_fineSelect}WHERE f.id=?', [id]);
    return rows.isEmpty ? null : Fine.fromMap(rows.first);
  }

  static Future<List<Fine>> fines({String? status, int? vehicleId, int? partyId, int? contractId, DateTime? from, DateTime? to}) async {
    final where = <String>[];
    final args = <Object?>[];
    void add(String w, Object? a) {
      where.add(w);
      args.add(a);
    }

    if (status != null) add('f.status=?', status);
    if (vehicleId != null) add('f.vehicle_id=?', vehicleId);
    if (partyId != null) add('f.party_id=?', partyId);
    if (contractId != null) add('f.contract_id=?', contractId);
    if (from != null) add('f.date>=?', from.toIso8601String());
    if (to != null) add('f.date<?', to.toIso8601String());
    final rows = await (await db).rawQuery(
        '$_fineSelect${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} '}ORDER BY f.date DESC LIMIT 1000', args);
    return rows.map(Fine.fromMap).toList();
  }

  /// Puts a fine on its renter's account: their balance goes up by it.
  static Future<bool> chargeFine(int id) async {
    final f = await fine(id);
    if (f == null || f.partyId == null || f.status == 'charged') return false;
    final d = await db;
    await d.transaction((t) async {
      await t.insert('payments', {
        'date': DateTime.now().toIso8601String(),
        'party_id': f.partyId,
        'amount': f.amount,
        'note': [f.number, f.description].whereType<String>().where((x) => x.isNotEmpty).join(' · '),
        'method': '',
        'kind': 'charge',
      });
      await t.rawUpdate('UPDATE parties SET balance=balance+? WHERE id=?', [f.amount, f.partyId]);
      await t.update('fines', {'status': 'charged'}, where: 'id=?', whereArgs: [id]);
    });
    return true;
  }

  static Future<void> setFineStatus(int id, String status) async {
    await (await db).update('fines', {'status': status}, where: 'id=?', whereArgs: [id]);
  }

  static Future<void> deleteFine(int id) async {
    await (await db).delete('fines', where: 'id=? AND status<>?', whereArgs: [id, 'charged']);
  }

  // ---------- maintenance ----------
  static Future<List<Maintenance>> maintenance({int? vehicleId, DateTime? from, DateTime? to, bool openOnly = false}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (vehicleId != null) {
      where.add('m.vehicle_id=?');
      args.add(vehicleId);
    }
    if (from != null) {
      where.add('m.date>=?');
      args.add(from.toIso8601String());
    }
    if (to != null) {
      where.add('m.date<?');
      args.add(to.toIso8601String());
    }
    if (openOnly) where.add('m.done=0');
    final rows = await (await db).rawQuery(
        'SELECT m.*, v.plate FROM maintenance m LEFT JOIN vehicles v ON v.id=m.vehicle_id '
        '${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} '}ORDER BY m.done, m.date DESC LIMIT 1000',
        args);
    return rows.map(Maintenance.fromMap).toList();
  }

  /// Saves a service or repair. While it is open the car is in the workshop;
  /// when it is done the car is available again, takes the odometer, and a
  /// service or oil change sets the next service from Settings.
  static Future<void> saveMaintenance(Maintenance m, {int? nextKm, DateTime? nextDate}) async {
    final d = await db;
    if (m.done) m.doneAt ??= DateTime.now();
    if (m.id == null) {
      m.id = await d.insert('maintenance', m.toMap());
    } else {
      await d.update('maintenance', m.toMap(), where: 'id=?', whereArgs: [m.id]);
    }
    final open = await d.rawQuery('SELECT 1 FROM maintenance WHERE vehicle_id=? AND done=0 LIMIT 1', [m.vehicleId]);
    final v = await vehicle(m.vehicleId);
    if (v != null) {
      await d.update(
          'vehicles',
          {
            if (open.isNotEmpty && v.status == 'available') 'status': 'maintenance',
            if (open.isEmpty && v.status == 'maintenance') 'status': 'available',
            if (m.km > v.mileage) 'mileage': m.km,
            if (m.done && nextKm != null) 'next_km': nextKm > 0 ? nextKm : null,
            if (m.done && nextDate != null) 'next_date': nextDate.toIso8601String(),
            'id': v.id,
          },
          where: 'id=?',
          whereArgs: [v.id]);
    }
    contractsChanged.value++;
  }

  static Future<void> deleteMaintenance(int id) async {
    final d = await db;
    final rows = await d.query('maintenance', where: 'id=?', whereArgs: [id]);
    await d.delete('maintenance', where: 'id=?', whereArgs: [id]);
    if (rows.isNotEmpty) {
      final vid = rows.first['vehicle_id'] as int;
      final open = await d.rawQuery('SELECT 1 FROM maintenance WHERE vehicle_id=? AND done=0 LIMIT 1', [vid]);
      if (open.isEmpty) {
        await d.update('vehicles', {'status': 'available'}, where: "id=? AND status='maintenance'", whereArgs: [vid]);
      }
    }
    contractsChanged.value++;
  }

  // ---------- seasons ----------
  static Future<List<Season>> seasons() async {
    final rows = await (await db).query('seasons', orderBy: 'date_from');
    return rows.map(Season.fromMap).toList();
  }

  static Future<void> saveSeason(Season s) async {
    final d = await db;
    if (s.id == null) {
      s.id = await d.insert('seasons', s.toMap());
    } else {
      await d.update('seasons', s.toMap(), where: 'id=?', whereArgs: [s.id]);
    }
  }

  static Future<void> deleteSeason(int id) async {
    await (await db).delete('seasons', where: 'id=?', whereArgs: [id]);
  }

  // ---------- staff ----------
  static Future<List<Staff>> staff({bool all = false, bool drivers = false}) async {
    final where = [if (!all) 'active=1', if (drivers) "role='driver'"];
    final rows = await (await db).query('staff', where: where.isEmpty ? null : where.join(' AND '), orderBy: 'name');
    return rows.map(Staff.fromMap).toList();
  }

  /// Drivers, or everyone when the workshop has none.
  static Future<List<Staff>> drivers() async {
    final d = await staff(drivers: true);
    return d.isNotEmpty ? d : staff();
  }

  /// Counter agents and managers, or everyone when there are none.
  static Future<List<Staff>> agents() async {
    final all = await staff();
    final t = all.where((s) => s.isAgent).toList();
    return t.isNotEmpty ? t : all;
  }

  static Future<Staff?> staffMember(int? id) async {
    if (id == null) return null;
    final rows = await (await db).query('staff', where: 'id=?', whereArgs: [id]);
    return rows.isEmpty ? null : Staff.fromMap(rows.first);
  }

  static Future<int> saveStaff(Staff st) async {
    final d = await db;
    if (st.id == null) return st.id = await d.insert('staff', st.toMap());
    await d.update('staff', st.toMap(), where: 'id=?', whereArgs: [st.id]);
    return st.id!;
  }

  /// Staff are hidden, not deleted, so past contracts keep their names.
  static Future<void> deleteStaff(int id) async {
    await (await db).update('staff', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  /// Each staff member's invoice lines in [from]..[to]: the line after the
  /// invoice discount and without tax, and the commission at the rate saved
  /// with the invoice.
  static Future<List<StaffCommission>> commissions(DateTime from, DateTime to) async {
    final rows = await (await db).rawQuery(
        'SELECT i.staff_id id, COALESCE(st.name, \'#\' || i.staff_id) name, COUNT(*) q, SUM($netLine) n, '
        'SUM($netLine * i.commission_pct / 100) c '
        'FROM sale_items i JOIN sales s ON s.id=i.sale_id LEFT JOIN staff st ON st.id=i.staff_id '
        'WHERE s.voided=0 AND i.staff_id IS NOT NULL AND s.date>=? AND s.date<? '
        'GROUP BY i.staff_id ORDER BY c DESC, n DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    double n(Object? v) => (v as num?)?.toDouble() ?? 0;
    return [
      for (final r in rows) StaffCommission(r['id'] as int, r['name'] as String, n(r['q']), r2(n(r['n'])), r2(n(r['c']))),
    ];
  }

  // ---------- deliveries, collections and transfers ----------
  static const _apptSelect = 'SELECT a.*, st.name AS staff_name, v.plate FROM appointments a '
      'LEFT JOIN staff st ON st.id=a.staff_id LEFT JOIN vehicles v ON v.id=a.vehicle_id ';

  static Future<List<Appointment>> appointments(DateTime from, DateTime to, {int? staffId, int? partyId}) async {
    final rows = await (await db).rawQuery(
        '${_apptSelect}WHERE a.start>=? AND a.start<?'
        '${staffId == null ? '' : ' AND a.staff_id=$staffId'}${partyId == null ? '' : ' AND a.party_id=$partyId'}'
        ' ORDER BY a.start',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map(Appointment.fromMap).toList();
  }

  /// A customer's bookings, newest first.
  static Future<List<Appointment>> clientAppointments(int partyId) async {
    final rows = await (await db).rawQuery('${_apptSelect}WHERE a.party_id=? ORDER BY a.start DESC', [partyId]);
    return rows.map(Appointment.fromMap).toList();
  }

  /// A contract's deliveries and collections.
  static Future<List<Appointment>> contractAppointments(int contractId) async {
    final rows = await (await db).rawQuery('${_apptSelect}WHERE a.contract_id=? ORDER BY a.start', [contractId]);
    return rows.map(Appointment.fromMap).toList();
  }

  static Future<Appointment?> appointment(int id) async {
    final rows = await (await db).rawQuery('${_apptSelect}WHERE a.id=?', [id]);
    return rows.isEmpty ? null : Appointment.fromMap(rows.first);
  }

  static Future<int> saveAppointment(Appointment a) async {
    final d = await db;
    if (a.id == null) {
      a.id = await d.insert('appointments', a.toMap());
    } else {
      await d.update('appointments', a.toMap(), where: 'id=?', whereArgs: [a.id]);
    }
    appointmentsChanged.value++;
    return a.id!;
  }

  static Future<void> setAppointment(int id, Map<String, Object?> values) async {
    await (await db).update('appointments', values, where: 'id=?', whereArgs: [id]);
  }

  static Future<void> deleteAppointment(int id) async {
    await (await db).delete('appointments', where: 'id=?', whereArgs: [id]);
  }

  /// Another live booking of the same staff member overlapping [a].
  static Future<Appointment?> clash(Appointment a) async {
    if (a.staffId == null) return null;
    final rows = await (await db).rawQuery(
        "${_apptSelect}WHERE a.staff_id=? AND a.status IN ('booked','confirmed') AND a.id<>? AND a.start<? AND a.start>=?",
        [a.staffId, a.id ?? -1, a.end.toIso8601String(), a.start.subtract(const Duration(days: 1)).toIso8601String()]);
    for (final r in rows) {
      final o = Appointment.fromMap(r);
      if (o.end.isAfter(a.start)) return o;
    }
    return null;
  }

  /// Ticks when bookings change outside the schedule screen.
  static final appointmentsChanged = ValueNotifier<int>(0);

  // ---------- ZATCA documents ----------
  static Future<int> addZatcaDoc(Map<String, Object?> row) async => (await db).insert('zatca_docs', row);

  static Future<Map<String, Object?>?> zatcaDoc(int saleId, String type) async {
    final rows = await (await db).query('zatca_docs',
        where: 'sale_id=? AND type=?', whereArgs: [saleId, type], orderBy: 'id DESC', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  /// Documents not yet accepted by ZATCA, oldest first.
  static Future<List<Map<String, Object?>>> zatcaPending() async =>
      (await db).query('zatca_docs', where: "status<>'reported'", orderBy: 'id');

  static Future<void> setZatcaStatus(int id, String status, String message) async {
    await (await db).update('zatca_docs', {'status': status, 'message': message}, where: 'id=?', whereArgs: [id]);
  }

  // ---------- purchases ----------
  static Future<int> savePurchase(Purchase pu, {bool updateCost = true}) async {
    final d = await db;
    return d.transaction((t) async {
      final id = await t.insert('purchases', pu.toMap()..remove('id'));
      for (final it in pu.items) {
        await t.insert('purchase_items', {...it.toMap(), 'purchase_id': id});
        if (it.productId != null) {
          await t.rawUpdate('UPDATE products SET stock=stock+? WHERE id=? AND track_stock=1', [it.qty, it.productId]);
          if (updateCost) {
            await t.rawUpdate('UPDATE products SET cost=? WHERE id=?', [it.cost, it.productId]);
          }
        }
      }
      final due = r2(pu.total - pu.paid);
      if (pu.partyId != null && due != 0) {
        await t.rawUpdate('UPDATE parties SET balance=balance+? WHERE id=?', [due, pu.partyId]);
      }
      return id;
    });
  }

  static const _purchaseSelect =
      'SELECT u.*, p.name AS party_name FROM purchases u LEFT JOIN parties p ON p.id=u.party_id ';

  static Future<List<Purchase>> purchases(DateTime from, DateTime to) async {
    final rows = await (await db).rawQuery(
        '${_purchaseSelect}WHERE u.date>=? AND u.date<? ORDER BY u.date DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map((r) => Purchase.fromMap(r, const [])).toList();
  }

  static Future<Purchase?> purchase(int id) async {
    final d = await db;
    final rows = await d.rawQuery('${_purchaseSelect}WHERE u.id=?', [id]);
    if (rows.isEmpty) return null;
    final items = await d.query('purchase_items', where: 'purchase_id=?', whereArgs: [id], orderBy: 'id');
    return Purchase.fromMap(rows.first, items.map(PurchaseItem.fromMap).toList());
  }

  // ---------- expenses ----------
  static Future<void> saveExpense(Expense e) async {
    final d = await db;
    if (e.id == null) {
      e.id = await d.insert('expenses', e.toMap()..remove('id'));
    } else {
      await d.update('expenses', e.toMap(), where: 'id=?', whereArgs: [e.id]);
    }
  }

  static Future<void> deleteExpense(int id) async {
    await (await db).delete('expenses', where: 'id=?', whereArgs: [id]);
  }

  static Future<List<Expense>> expenses(DateTime from, DateTime to) async {
    final rows = await (await db).rawQuery(
        'SELECT * FROM expenses WHERE date>=? AND date<? ORDER BY date DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map(Expense.fromMap).toList();
  }

  // ---------- reports ----------
  /// Money received in [from]..[to]: paid on invoices (not from prepaid
  /// credit), paid later, on account and top-ups.
  static Future<double> collected(DateTime from, DateTime to) async {
    final d = await db;
    final a = [from.toIso8601String(), to.toIso8601String()];
    final s = (await d.rawQuery(
            "SELECT SUM(paid) t FROM sales WHERE voided=0 AND method<>'wallet' AND date>=? AND date<?", a))
        .first['t'];
    final p = (await d.rawQuery(
            "SELECT SUM(p.amount) t FROM payments p JOIN parties x ON x.id=p.party_id "
            "WHERE x.kind='C' AND p.kind NOT IN ('bonus','charge') AND COALESCE(p.method,'')<>'wallet' AND p.date>=? AND p.date<?",
            a))
        .first['t'];
    return r2(((s as num?)?.toDouble() ?? 0) + ((p as num?)?.toDouble() ?? 0));
  }

  static Future<Report> report(DateTime from, DateTime to) async {
    final d = await db;
    final a = [from.toIso8601String(), to.toIso8601String()];
    double n(Object? v) => (v as num?)?.toDouble() ?? 0;
    final s = (await d.rawQuery(
        'SELECT COUNT(*) c, SUM(total) t, SUM(discount) dis, SUM(tax) tax '
        'FROM sales WHERE voided=0 AND date>=? AND date<?',
        a))
        .first;
    final cogs = (await d.rawQuery(
        'SELECT SUM(i.qty*i.cost) c FROM sale_items i JOIN sales s ON s.id=i.sale_id '
        'WHERE s.voided=0 AND s.date>=? AND s.date<?',
        a))
        .first;
    final exp = (await d.rawQuery('SELECT SUM(amount) t FROM expenses WHERE date>=? AND date<?', a)).first;
    // Services and repairs of the fleet are running costs too.
    final fleet = n((await d.rawQuery('SELECT SUM(cost) t FROM maintenance WHERE date>=? AND date<?', a)).first['t']);
    final pur = (await d.rawQuery('SELECT SUM(total) t FROM purchases WHERE date>=? AND date<?', a)).first;
    final top = await d.rawQuery(
        'SELECT i.name, SUM(i.qty) q, SUM(i.qty*i.price) t FROM sale_items i JOIN sales s ON s.id=i.sale_id '
        'WHERE s.voided=0 AND s.date>=? AND s.date<? GROUP BY i.name ORDER BY t DESC LIMIT 10',
        a);
    final byExp = await d.rawQuery(
        "SELECT COALESCE(NULLIF(category,''),'-') c, SUM(amount) t FROM expenses WHERE date>=? AND date<? "
        'GROUP BY c ORDER BY t DESC',
        a);
    final recv = (await d.rawQuery("SELECT SUM(balance) t FROM parties WHERE kind='C' AND balance>0")).first;
    final payable = (await d.rawQuery("SELECT SUM(balance) t FROM parties WHERE kind='S'")).first;
    final stock = (await d.rawQuery(
            'SELECT SUM(stock*cost) c, SUM(stock*price) p FROM products WHERE active=1 AND track_stock=1 AND stock>0'))
        .first;
    // Sales are stored tax-inclusive; revenue excludes tax collected.
    final revenue = n(s['t']) - n(s['tax']);
    return Report(
      count: (s['c'] as int?) ?? 0,
      sales: n(s['t']),
      tax: n(s['tax']),
      discount: n(s['dis']),
      collected: await collected(from, to),
      cogs: n(cogs['c']),
      gross: revenue - n(cogs['c']),
      expenses: n(exp['t']) + fleet,
      purchases: n(pur['t']),
      receivable: n(recv['t']),
      payable: n(payable['t']),
      stockCost: n(stock['c']),
      stockValue: n(stock['p']),
      top: top.map((r) => (r['name'] as String, n(r['q']), n(r['t']))).toList(),
      expenseByCategory: [
        if (fleet > 0) (maintenanceCategory, fleet),
        ...byExp.map((r) => (r['c'] as String, n(r['t']))),
      ]..sort((x, y) => y.$2.compareTo(x.$2)),
    );
  }

  /// Sales totals across [from]..[to] (to exclusive): one bar a day for up to
  /// 62 days, otherwise one a month. Returns (bucket start, total, monthly).
  static Future<(List<(DateTime, double)>, bool)> series(DateTime from, DateTime to) async {
    final monthly = to.difference(from).inDays > 62;
    final len = monthly ? 7 : 10;
    final rows = await (await db).rawQuery(
        'SELECT substr(date,1,$len) d, SUM(total) t FROM sales WHERE voided=0 AND date>=? AND date<? GROUP BY d',
        [from.toIso8601String(), to.toIso8601String()]);
    final m = {for (final r in rows) r['d'] as String: (r['t'] as num?)?.toDouble() ?? 0};
    final out = <(DateTime, double)>[];
    var d = monthly ? DateTime(from.year, from.month) : DateTime(from.year, from.month, from.day);
    while (d.isBefore(to) && out.length < 400) {
      out.add((d, m[d.toIso8601String().substring(0, len)] ?? 0));
      d = monthly ? DateTime(d.year, d.month + 1) : DateTime(d.year, d.month, d.day + 1);
    }
    return (out, monthly);
  }

  /// Daily totals for the last [days] days (oldest first).
  static Future<List<(DateTime, double)>> daily(int days) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(Duration(days: days - 1));
    final rows = await (await db).rawQuery(
        'SELECT substr(date,1,10) d, SUM(total) t FROM sales WHERE voided=0 AND date>=? GROUP BY d',
        [start.toIso8601String()]);
    final m = {for (final r in rows) r['d'] as String: (r['t'] as num).toDouble()};
    return List.generate(days, (i) {
      final day = start.add(Duration(days: i));
      final k = day.toIso8601String().substring(0, 10);
      return (day, m[k] ?? 0);
    });
  }
}
