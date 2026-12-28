import 'dart:convert';

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;
int _i(Object? v) => (v as num?)?.toInt() ?? 0;
DateTime? _dt(Object? v) => v == null || (v as String).isEmpty ? null : DateTime.tryParse(v);
String? _s(String? v) => (v ?? '').trim().isEmpty ? null : v!.trim();

/// What a line on the price list is: an extra charged for every rental day
/// (a child seat, GPS, full insurance, an extra driver), a fee charged once
/// (delivery to the customer, airport pick-up, cleaning, one-way return), or
/// a spare part or supply the company keeps in stock for its own cars.
const itemKinds = ['daily', 'once', 'part'];

/// An item on the price list: an extra, a fee or a spare part.
class Product {
  int? id;
  String name;

  /// The item's own code; also its barcode.
  String? barcode;
  String? category;

  /// daily, once or part.
  String kind;
  String? brand;
  double price;
  double cost;
  double stock;
  String? unit;
  double lowStock;
  bool trackStock;

  Product({
    this.id,
    required this.name,
    this.barcode,
    this.category,
    this.kind = 'daily',
    this.brand,
    this.price = 0,
    this.cost = 0,
    this.stock = 0,
    this.unit,
    this.lowStock = 0,
    this.trackStock = false,
  });

  bool get isLow => trackStock && stock <= lowStock;
  bool get isDaily => kind == 'daily';
  bool get isPart => kind == 'part';

  factory Product.fromMap(Map<String, Object?> m) => Product(
        id: m['id'] as int?,
        name: m['name'] as String,
        barcode: m['barcode'] as String?,
        category: m['category'] as String?,
        kind: (m['kind'] as String?) ?? 'daily',
        brand: m['brand'] as String?,
        price: _d(m['price']),
        cost: _d(m['cost']),
        stock: _d(m['stock']),
        unit: m['unit'] as String?,
        lowStock: _d(m['low_stock']),
        trackStock: (m['track_stock'] as int? ?? 0) == 1,
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'barcode': (barcode ?? '').isEmpty ? null : barcode,
        'category': (category ?? '').isEmpty ? null : category,
        'kind': kind,
        'brand': _s(brand),
        'price': price,
        'cost': cost,
        'stock': stock,
        'unit': unit,
        'low_stock': lowStock,
        'track_stock': trackStock ? 1 : 0,
      };
}

/// The kinds of identity document a renter shows.
const idTypes = ['national', 'iqama', 'passport', 'gcc'];

/// A customer (kind 'C': a renter or a company that rents) or a supplier ('S').
class Party {
  int? id;
  String kind;
  String name;
  String? phone;
  String? email;

  /// Where to deliver and collect the car.
  String? address;

  /// Notes, e.g. "corporate rate, monthly invoice".
  String? note;

  /// Positive: the customer owes the company (we owe a supplier). Negative:
  /// prepaid credit (an advance) the customer can spend on invoices.
  double balance;

  /// Customer number, given automatically.
  String? code;

  /// Commercial registration and VAT numbers, for a business customer.
  String? crNo;
  String? vatNo;

  /// Who to deal with at a business.
  String? contact;

  /// A standing discount on every rental, in percent (0 = none).
  double discountPct;

  /// The renter's identity document: national, iqama, passport or gcc.
  String? idType;
  String? idNo;
  DateTime? idExpiry;
  String? nationality;
  DateTime? birthDate;

  /// The renter's driving licence.
  String? licenceNo;
  DateTime? licenceExpiry;

  /// Not to be rented to again (the reason is in [note]).
  bool blocked;

  Party({
    this.id,
    required this.kind,
    required this.name,
    this.phone,
    this.email,
    this.address,
    this.note,
    this.balance = 0,
    this.code,
    this.crNo,
    this.vatNo,
    this.contact,
    this.discountPct = 0,
    this.idType,
    this.idNo,
    this.idExpiry,
    this.nationality,
    this.birthDate,
    this.licenceNo,
    this.licenceExpiry,
    this.blocked = false,
  });

  bool get isClient => kind == 'C';
  bool get isBusiness => (crNo ?? '').isNotEmpty || (vatNo ?? '').isNotEmpty;

  /// Prepaid money (an advance) the customer can spend on invoices.
  double get credit => balance < 0 ? -balance : 0;

  /// Age in whole years on [at] (null when the birth date is not known).
  int? ageAt(DateTime at) {
    final b = birthDate;
    if (b == null) return null;
    var y = at.year - b.year;
    if (at.month < b.month || (at.month == b.month && at.day < b.day)) y--;
    return y;
  }

  factory Party.fromMap(Map<String, Object?> m) => Party(
        id: m['id'] as int?,
        kind: m['kind'] as String,
        name: m['name'] as String,
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        address: m['address'] as String?,
        note: m['note'] as String?,
        balance: _d(m['balance']),
        code: m['code'] as String?,
        crNo: m['cr_no'] as String?,
        vatNo: m['vat_no'] as String?,
        contact: m['contact'] as String?,
        discountPct: _d(m['discount_pct']),
        idType: m['id_type'] as String?,
        idNo: m['id_no'] as String?,
        idExpiry: _dt(m['id_expiry']),
        nationality: m['nationality'] as String?,
        birthDate: _dt(m['birth_date']),
        licenceNo: m['licence_no'] as String?,
        licenceExpiry: _dt(m['licence_expiry']),
        blocked: (m['blocked'] as int? ?? 0) == 1,
      );

  Map<String, Object?> toMap() => {
        'kind': kind,
        'name': name,
        'phone': phone,
        'email': email,
        'address': address,
        'note': note,
        'balance': balance,
        'code': _s(code),
        'cr_no': _s(crNo),
        'vat_no': _s(vatNo),
        'contact': _s(contact),
        'discount_pct': discountPct,
        'id_type': _s(idType),
        'id_no': _s(idNo),
        'id_expiry': idExpiry?.toIso8601String(),
        'nationality': _s(nationality),
        'birth_date': birthDate?.toIso8601String(),
        'licence_no': _s(licenceNo),
        'licence_expiry': licenceExpiry?.toIso8601String(),
        'blocked': blocked ? 1 : 0,
      };
}

/// A car of the rental fleet: its plate and details, its prices, the
/// kilometres included per day, the deposit, and its papers and service.
class Vehicle {
  int? id;

  /// The number plate as written on the car, e.g. "ABC 1234" or "أ ب ج 1234".
  String plate;
  String? vin;
  String? make;
  String? model;
  int? year;
  String? color;

  /// economy, compact, midsize, suv, luxury, van, pickup or bus.
  String category;

  /// auto or manual.
  String transmission;
  int seats;

  /// petrol, diesel, hybrid, electric or gas.
  String? fuel;

  /// Fuel tank size in litres, for the refuelling charge.
  double tank;

  /// The odometer now, in km.
  int mileage;

  /// Prices per day, per week and per month (0 = not offered; days are used).
  double rateDay;
  double rateWeek;
  double rateMonth;

  /// Kilometres included per rental day (0 = unlimited) and the price of
  /// each kilometre over.
  int kmDay;
  double extraKm;

  /// The security deposit taken when the car goes out.
  double deposit;

  /// available, maintenance (in the workshop) or out (out of service).
  /// Rented and reserved come from the car's contracts.
  String status;

  /// The branch the car is at.
  String? branch;

  /// Expiry of the insurance, the registration (istimara) and the periodic
  /// inspection.
  DateTime? insuranceExpiry;
  DateTime? registrationExpiry;
  DateTime? inspectionExpiry;

  /// When the next service is due, by km and by date.
  int? nextServiceKm;
  DateTime? nextServiceDate;

  /// What the car cost, for the profit of each car.
  double purchasePrice;
  String? note;

  /// Its current contract, if it is out or reserved (from the database).
  int? contractId;
  String? contractStatus;
  String? rentedTo;
  DateTime? dueAt;

  Vehicle({
    this.id,
    required this.plate,
    this.vin,
    this.make,
    this.model,
    this.year,
    this.color,
    this.category = 'economy',
    this.transmission = 'auto',
    this.seats = 5,
    this.fuel = 'petrol',
    this.tank = 50,
    this.mileage = 0,
    this.rateDay = 0,
    this.rateWeek = 0,
    this.rateMonth = 0,
    this.kmDay = 300,
    this.extraKm = 0,
    this.deposit = 0,
    this.status = 'available',
    this.branch,
    this.insuranceExpiry,
    this.registrationExpiry,
    this.inspectionExpiry,
    this.nextServiceKm,
    this.nextServiceDate,
    this.purchasePrice = 0,
    this.note,
    this.contractId,
    this.contractStatus,
    this.rentedTo,
    this.dueAt,
  });

  static const fuels = ['petrol', 'diesel', 'hybrid', 'electric', 'gas'];
  static const categories = ['economy', 'compact', 'midsize', 'suv', 'luxury', 'van', 'pickup', 'bus'];
  static const transmissions = ['auto', 'manual'];
  static const statuses = ['available', 'maintenance', 'out'];

  /// "Toyota Camry 2019".
  String get title => [make, model, if (year != null && year! > 0) '$year'].where((x) => (x ?? '').isNotEmpty).join(' ');

  /// "ABC 1234 · Toyota Camry 2019".
  String get label => [plate, title].where((x) => x.isNotEmpty).join(' · ');

  /// Where the car is now: rented, reserved (for a later rental, but here
  /// now), or its own status.
  String get state => contractStatus == 'open' ? 'rented' : (status != 'available' ? status : (contractStatus == 'reserved' ? 'reserved' : 'available'));

  /// Can go out on a rental now.
  bool get rentable => status == 'available' && contractStatus != 'open';

  /// The next service is due now, by date or by [km] on the odometer.
  bool serviceDue([DateTime? now, int? km]) =>
      (nextServiceDate != null && !nextServiceDate!.isAfter(now ?? DateTime.now())) ||
      (nextServiceKm != null && nextServiceKm! > 0 && (km ?? mileage) >= nextServiceKm!);

  /// Papers that expire within [days] days (or have expired): insurance,
  /// registration, inspection.
  List<(String, DateTime)> expiring([int days = 30, DateTime? now]) {
    final limit = (now ?? DateTime.now()).add(Duration(days: days));
    return [
      if (insuranceExpiry != null && insuranceExpiry!.isBefore(limit)) ('insurance', insuranceExpiry!),
      if (registrationExpiry != null && registrationExpiry!.isBefore(limit)) ('registration', registrationExpiry!),
      if (inspectionExpiry != null && inspectionExpiry!.isBefore(limit)) ('inspection', inspectionExpiry!),
    ];
  }

  /// Needs attention: a paper expiring soon or a service due.
  bool get needsAttention => expiring().isNotEmpty || serviceDue();

  /// Plates are compared without spaces, dashes or case.
  static String plateKey(String p) => p.toUpperCase().replaceAll(RegExp(r'[\s\-_.]'), '');

  factory Vehicle.fromMap(Map<String, Object?> m) => Vehicle(
        id: m['id'] as int?,
        plate: (m['plate'] as String?) ?? '',
        vin: m['vin'] as String?,
        make: m['make'] as String?,
        model: m['model'] as String?,
        year: m['year'] as int?,
        color: m['color'] as String?,
        category: (m['category'] as String?) ?? 'economy',
        transmission: (m['transmission'] as String?) ?? 'auto',
        seats: (m['seats'] as int?) ?? 5,
        fuel: m['fuel'] as String?,
        tank: m['tank'] == null ? 50 : _d(m['tank']),
        mileage: _i(m['mileage']),
        rateDay: _d(m['rate_day']),
        rateWeek: _d(m['rate_week']),
        rateMonth: _d(m['rate_month']),
        kmDay: _i(m['km_day']),
        extraKm: _d(m['extra_km']),
        deposit: _d(m['deposit']),
        status: (m['status'] as String?) ?? 'available',
        branch: m['branch'] as String?,
        insuranceExpiry: _dt(m['ins_expiry']),
        registrationExpiry: _dt(m['reg_expiry']),
        inspectionExpiry: _dt(m['insp_expiry']),
        nextServiceKm: m['next_km'] as int?,
        nextServiceDate: _dt(m['next_date']),
        purchasePrice: _d(m['purchase_price']),
        note: m['note'] as String?,
        contractId: m['c_id'] as int?,
        contractStatus: m['c_status'] as String?,
        rentedTo: m['c_party'] as String?,
        dueAt: _dt(m['c_due']),
      );

  Map<String, Object?> toMap() => {
        'plate': plate.trim(),
        'plate_key': plateKey(plate),
        'vin': _s(vin)?.toUpperCase(),
        'make': _s(make),
        'model': _s(model),
        'year': year,
        'color': _s(color),
        'category': category,
        'transmission': transmission,
        'seats': seats,
        'fuel': _s(fuel),
        'tank': tank,
        'mileage': mileage,
        'rate_day': rateDay,
        'rate_week': rateWeek,
        'rate_month': rateMonth,
        'km_day': kmDay,
        'extra_km': extraKm,
        'deposit': deposit,
        'status': status,
        'branch': _s(branch),
        'ins_expiry': insuranceExpiry?.toIso8601String(),
        'reg_expiry': registrationExpiry?.toIso8601String(),
        'insp_expiry': inspectionExpiry?.toIso8601String(),
        'next_km': nextServiceKm,
        'next_date': nextServiceDate?.toIso8601String(),
        'purchase_price': purchasePrice,
        'note': _s(note),
      };
}

/// One line of an invoice: the rental, kilometres over, an extra, a fee, a
/// damage or a part.
class SaleItem {
  int? productId;
  String name;
  double qty;
  double price;
  double cost;

  /// rent, km, late, fuel, season, daily, once, damage or part; null for a line typed in.
  String? kind;

  /// A note such as "17 days" or "front bumper".
  String? note;

  /// Who rented the car out (optional), their commission rate at the time
  /// of the sale, and their name for display.
  int? staffId;
  double commissionPct;
  String? staffName;

  SaleItem({
    this.productId,
    required this.name,
    required this.qty,
    required this.price,
    required this.cost,
    this.kind,
    this.note,
    this.staffId,
    this.commissionPct = 0,
    this.staffName,
  });

  double get total => qty * price;

  factory SaleItem.fromMap(Map<String, Object?> m) => SaleItem(
        productId: m['product_id'] as int?,
        name: m['name'] as String,
        qty: _d(m['qty']),
        price: _d(m['price']),
        cost: _d(m['cost']),
        kind: m['kind'] as String?,
        note: m['note'] as String?,
        staffId: m['staff_id'] as int?,
        commissionPct: _d(m['commission_pct']),
        staffName: m['staff_name'] as String?,
      );

  Map<String, Object?> toMap() => {
        'product_id': productId,
        'name': name,
        'qty': qty,
        'price': price,
        'cost': cost,
        'kind': kind,
        'note': _s(note),
        'staff_id': staffId,
        'commission_pct': commissionPct,
      };
}

/// An invoice: the bill for a rental contract, or another sale. Once
/// saved it is not changed (a Saudi Phase 2 invoice is signed); it is
/// cancelled with a credit note instead.
class Sale {
  int? id;
  DateTime date;
  int? partyId;
  String? partyName;
  String? partyPhone;
  double subtotal;
  double discount;
  double service;
  double tax;
  double total;
  double paid;

  /// cash, card, transfer, credit (pay later) or wallet (prepaid credit).
  String method;
  String? note;
  bool voided;
  List<SaleItem> items;

  /// The staff member who made the invoice.
  int? staffId;
  String? staffName;

  /// The contract it bills and the car, with its plate and the odometer on return.
  int? contractId;
  int? vehicleId;
  String? plate;
  String? vehicleTitle;
  int mileage;

  Sale({
    this.id,
    required this.date,
    this.partyId,
    this.partyName,
    this.partyPhone,
    required this.subtotal,
    this.discount = 0,
    this.service = 0,
    this.tax = 0,
    required this.total,
    required this.paid,
    this.method = 'cash',
    this.note,
    this.voided = false,
    this.items = const [],
    this.staffId,
    this.staffName,
    this.contractId,
    this.vehicleId,
    this.plate,
    this.vehicleTitle,
    this.mileage = 0,
  });

  /// What the customer still owes on this invoice.
  double get due => total - paid;

  /// The invoice number as printed.
  String get ticket => ticketOf(id);

  factory Sale.fromMap(Map<String, Object?> m, List<SaleItem> items) => Sale(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        partyPhone: m['party_phone'] as String?,
        subtotal: _d(m['subtotal']),
        discount: _d(m['discount']),
        service: _d(m['service']),
        tax: _d(m['tax']),
        total: _d(m['total']),
        paid: _d(m['paid']),
        method: (m['method'] as String?) ?? 'cash',
        note: m['note'] as String?,
        voided: (m['voided'] as int? ?? 0) == 1,
        items: items,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        contractId: m['contract_id'] as int?,
        vehicleId: m['vehicle_id'] as int?,
        plate: m['plate'] as String?,
        vehicleTitle: _vehicleTitle(m),
        mileage: _i(m['mileage']),
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'party_id': partyId,
        'subtotal': subtotal,
        'discount': discount,
        'service': service,
        'tax': tax,
        'total': total,
        'paid': paid,
        'method': method,
        'note': note,
        'staff_id': staffId,
        'contract_id': contractId,
        'vehicle_id': vehicleId,
        'mileage': mileage,
      };
}

String? _vehicleTitle(Map<String, Object?> m) {
  final t = [m['make'], m['model'], if (_i(m['year']) > 0) '${m['year']}']
      .whereType<String>()
      .where((x) => x.isNotEmpty)
      .join(' ');
  return t.isEmpty ? null : t;
}

/// A contract or invoice number as printed: five digits, e.g. 00042.
String ticketOf(int? id) => '${id ?? 0}'.padLeft(5, '0');

/// The spots on the car checked when it goes out and comes back, with their
/// place on the top-view drawing (x and y from 0 to 1, the front at the top).
const damagePoints = <String, (double, double)>{
  'front_bumper': (0.5, 0.04),
  'bonnet': (0.5, 0.17),
  'windscreen': (0.5, 0.30),
  'roof': (0.5, 0.50),
  'rear_glass': (0.5, 0.72),
  'boot': (0.5, 0.84),
  'rear_bumper': (0.5, 0.96),
  'front_left_fender': (0.12, 0.17),
  'front_right_fender': (0.88, 0.17),
  'front_left_door': (0.10, 0.40),
  'front_right_door': (0.90, 0.40),
  'rear_left_door': (0.10, 0.60),
  'rear_right_door': (0.90, 0.60),
  'rear_left_fender': (0.12, 0.83),
  'rear_right_fender': (0.88, 0.83),
  'left_mirror': (-0.02, 0.32),
  'right_mirror': (1.02, 0.32),
};

/// Things inside or with the car, checked at the same time.
const checkItems = ['interior', 'spare_tyre', 'jack_tools', 'papers', 'keys', 'ac_ok', 'clean'];

/// How a spot was found: ok, scratch, dent, broken (or cracked) or missing.
const damageStates = ['ok', 'scratch', 'dent', 'broken', 'missing'];

/// A contract's extra or fee: charged per rental day (daily) or once (once),
/// or a damage or other charge added on return.
class ContractItem {
  int? id;
  int? productId;
  String name;

  /// daily, once, damage or other.
  String kind;
  double qty;
  double price;
  double cost;
  String? note;

  ContractItem({
    this.id,
    this.productId,
    required this.name,
    this.kind = 'daily',
    this.qty = 1,
    this.price = 0,
    this.cost = 0,
    this.note,
  });

  bool get daily => kind == 'daily';

  /// The line's total for a rental of [days] days.
  double totalFor(int days) => qty * price * (daily ? days : 1);

  ContractItem copy() => ContractItem.fromMap({...toMap(), 'id': id});

  factory ContractItem.fromMap(Map<String, Object?> m) => ContractItem(
        id: m['id'] as int?,
        productId: m['product_id'] as int?,
        name: m['name'] as String,
        kind: (m['kind'] as String?) ?? 'daily',
        qty: _d(m['qty']),
        price: _d(m['price']),
        cost: _d(m['cost']),
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() => {
        'product_id': productId,
        'name': name,
        'kind': kind,
        'qty': qty,
        'price': price,
        'cost': cost,
        'note': _s(note),
      };
}

/// A rental agreement: a reservation (status reserved), a car out with the
/// renter (open), returned and invoiced (closed), or cancelled. It keeps the
/// car's condition, odometer and fuel when it went out and came back, the
/// prices agreed, the deposit and the extras.
class Contract {
  int? id;
  DateTime date;

  /// reserved, open, closed or cancelled.
  String status;
  int? partyId;
  String? partyName;
  String? partyPhone;
  int? vehicleId;
  String? plate;
  String? vehicleTitle;

  /// A second driver allowed to drive the car.
  String? driver2;
  String? driver2Licence;

  /// Who rented the car out.
  int? staffId;
  String? staffName;

  /// Where the car goes out from and is to come back to.
  String? branchOut;
  String? branchIn;

  /// When the car goes out, when it is due back, and when it came back.
  DateTime outAt;
  DateTime dueAt;
  DateTime? returnedAt;

  /// The odometer and fuel (in eighths, 0..8) out and in.
  int kmOut;
  int? kmIn;
  int fuelOut;
  int? fuelIn;

  /// The car's condition out and in: spot -> scratch / dent / broken /
  /// missing (spots not listed are ok), and the check items found missing.
  Map<String, String> damageOut;
  Map<String, String> damageIn;
  String? notesOut;
  String? notesIn;

  /// Photos taken out and in (file paths on the device that took them).
  List<String> photosOut;
  List<String> photosIn;

  /// The prices agreed, copied from the car when the contract is made.
  double rateDay;
  double rateWeek;
  double rateMonth;
  int kmDay;
  double extraKm;

  /// The deposit taken, how, what of it paid the invoice, and what was given back.
  double deposit;
  String depositMethod;
  double depositUsed;
  double depositReturned;

  /// A discount on the rental, in percent.
  double discountPct;

  /// The invoice made on return.
  int? saleId;
  String? note;
  List<ContractItem> items;

  Contract({
    this.id,
    required this.date,
    this.status = 'open',
    this.partyId,
    this.partyName,
    this.partyPhone,
    this.vehicleId,
    this.plate,
    this.vehicleTitle,
    this.driver2,
    this.driver2Licence,
    this.staffId,
    this.staffName,
    this.branchOut,
    this.branchIn,
    required this.outAt,
    required this.dueAt,
    this.returnedAt,
    this.kmOut = 0,
    this.kmIn,
    this.fuelOut = 8,
    this.fuelIn,
    Map<String, String>? damageOut,
    Map<String, String>? damageIn,
    this.notesOut,
    this.notesIn,
    List<String>? photosOut,
    List<String>? photosIn,
    this.rateDay = 0,
    this.rateWeek = 0,
    this.rateMonth = 0,
    this.kmDay = 0,
    this.extraKm = 0,
    this.deposit = 0,
    this.depositMethod = 'cash',
    this.depositUsed = 0,
    this.depositReturned = 0,
    this.discountPct = 0,
    this.saleId,
    this.note,
    List<ContractItem>? items,
  })  : damageOut = damageOut ?? {},
        damageIn = damageIn ?? {},
        photosOut = photosOut ?? [],
        photosIn = photosIn ?? [],
        items = items ?? [];

  static const statuses = ['reserved', 'open', 'closed', 'cancelled'];

  bool get reserved => status == 'reserved';
  bool get open => status == 'open';
  bool get closed => status == 'closed';
  bool get cancelled => status == 'cancelled';

  /// Reserved or out: holds the car.
  bool get live => reserved || open;

  /// Out past the time it was due back.
  bool isOverdue([DateTime? now]) => open && dueAt.isBefore(now ?? DateTime.now());

  /// Due back today (and not overdue yet).
  bool dueToday([DateTime? now]) {
    final n = now ?? DateTime.now();
    return open && !isOverdue(n) && dueAt.year == n.year && dueAt.month == n.month && dueAt.day == n.day;
  }

  /// A reservation whose start has passed without the car going out.
  bool isNoShow([DateTime? now]) => reserved && outAt.isBefore((now ?? DateTime.now()).subtract(const Duration(hours: 2)));

  bool get invoiced => saleId != null;

  /// Kilometres driven, once returned.
  int get driven => kmIn == null ? 0 : (kmIn! - kmOut).clamp(0, 1 << 31);

  /// The deposit still held.
  double get depositHeld => deposit - depositUsed - depositReturned;

  /// Spots marked damaged on return that were fine when the car went out.
  List<String> get newDamage => [
        for (final e in damageIn.entries)
          if (e.value != 'ok' && (damageOut[e.key] ?? 'ok') != e.value) e.key
      ];

  String get ticket => ticketOf(id);

  static Map<String, String> decodeMap(String? s) {
    if (s == null || s.isEmpty) return {};
    try {
      return (jsonDecode(s) as Map).map((k, v) => MapEntry('$k', '$v'));
    } catch (_) {
      return {};
    }
  }

  static List<String> decodeList(String? s) {
    if (s == null || s.isEmpty) return [];
    try {
      return [for (final x in jsonDecode(s) as List) '$x'];
    } catch (_) {
      return [];
    }
  }

  factory Contract.fromMap(Map<String, Object?> m, [List<ContractItem>? items]) => Contract(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        status: (m['status'] as String?) ?? 'open',
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        partyPhone: m['party_phone'] as String?,
        vehicleId: m['vehicle_id'] as int?,
        plate: m['plate'] as String?,
        vehicleTitle: _vehicleTitle(m),
        driver2: m['driver2'] as String?,
        driver2Licence: m['driver2_licence'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        branchOut: m['branch_out'] as String?,
        branchIn: m['branch_in'] as String?,
        outAt: DateTime.parse(m['out_at'] as String),
        dueAt: DateTime.parse(m['due_at'] as String),
        returnedAt: _dt(m['returned_at']),
        kmOut: _i(m['km_out']),
        kmIn: m['km_in'] as int?,
        fuelOut: (m['fuel_out'] as int?) ?? 8,
        fuelIn: m['fuel_in'] as int?,
        damageOut: decodeMap(m['damage_out'] as String?),
        damageIn: decodeMap(m['damage_in'] as String?),
        notesOut: m['notes_out'] as String?,
        notesIn: m['notes_in'] as String?,
        photosOut: decodeList(m['photos_out'] as String?),
        photosIn: decodeList(m['photos_in'] as String?),
        rateDay: _d(m['rate_day']),
        rateWeek: _d(m['rate_week']),
        rateMonth: _d(m['rate_month']),
        kmDay: _i(m['km_day']),
        extraKm: _d(m['extra_km']),
        deposit: _d(m['deposit']),
        depositMethod: (m['deposit_method'] as String?) ?? 'cash',
        depositUsed: _d(m['deposit_used']),
        depositReturned: _d(m['deposit_returned']),
        discountPct: _d(m['discount_pct']),
        saleId: m['sale_id'] as int?,
        note: m['note'] as String?,
        items: items,
      );

  Map<String, Object?> toMap() => {
        'date': date.toIso8601String(),
        'status': status,
        'party_id': partyId,
        'vehicle_id': vehicleId,
        'driver2': _s(driver2),
        'driver2_licence': _s(driver2Licence),
        'staff_id': staffId,
        'branch_out': _s(branchOut),
        'branch_in': _s(branchIn),
        'out_at': outAt.toIso8601String(),
        'due_at': dueAt.toIso8601String(),
        'returned_at': returnedAt?.toIso8601String(),
        'km_out': kmOut,
        'km_in': kmIn,
        'fuel_out': fuelOut,
        'fuel_in': fuelIn,
        'damage_out': damageOut.isEmpty ? null : jsonEncode(damageOut),
        'damage_in': damageIn.isEmpty ? null : jsonEncode(damageIn),
        'notes_out': _s(notesOut),
        'notes_in': _s(notesIn),
        'photos_out': photosOut.isEmpty ? null : jsonEncode(photosOut),
        'photos_in': photosIn.isEmpty ? null : jsonEncode(photosIn),
        'rate_day': rateDay,
        'rate_week': rateWeek,
        'rate_month': rateMonth,
        'km_day': kmDay,
        'extra_km': extraKm,
        'deposit': deposit,
        'deposit_method': depositMethod,
        'deposit_used': depositUsed,
        'deposit_returned': depositReturned,
        'discount_pct': discountPct,
        'sale_id': saleId,
        'note': _s(note),
      };
}

/// A traffic fine (or a toll or parking ticket) that came for a fleet car,
/// matched to the contract the car was on at that time.
class Fine {
  int? id;
  DateTime date;
  int? vehicleId;
  String? plate;
  int? contractId;
  int? partyId;
  String? partyName;

  /// The violation number on the notice.
  String? number;
  String? description;
  String? place;
  double amount;

  /// open (not dealt with yet), charged (put on the renter's account),
  /// paid (the company paid it) or waived.
  String status;
  String? note;

  Fine({
    this.id,
    required this.date,
    this.vehicleId,
    this.plate,
    this.contractId,
    this.partyId,
    this.partyName,
    this.number,
    this.description,
    this.place,
    this.amount = 0,
    this.status = 'open',
    this.note,
  });

  static const statuses = ['open', 'charged', 'paid', 'waived'];

  factory Fine.fromMap(Map<String, Object?> m) => Fine(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        vehicleId: m['vehicle_id'] as int?,
        plate: m['plate'] as String?,
        contractId: m['contract_id'] as int?,
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        number: m['number'] as String?,
        description: m['description'] as String?,
        place: m['place'] as String?,
        amount: _d(m['amount']),
        status: (m['status'] as String?) ?? 'open',
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() => {
        'date': date.toIso8601String(),
        'vehicle_id': vehicleId,
        'contract_id': contractId,
        'party_id': partyId,
        'number': _s(number),
        'description': _s(description),
        'place': _s(place),
        'amount': amount,
        'status': status,
        'note': _s(note),
      };
}

/// A service, repair or other work on a fleet car, with its cost. While the
/// work is open the car is in the workshop and can't be rented.
class Maintenance {
  int? id;
  int vehicleId;
  String? plate;
  DateTime date;
  int km;

  /// service, oil, tyres, brakes, battery, repair, accident, wash or other.
  String kind;
  double cost;

  /// The workshop or supplier.
  String? garage;
  String? note;

  /// Finished: the car is back.
  bool done;
  DateTime? doneAt;

  Maintenance({
    this.id,
    required this.vehicleId,
    this.plate,
    required this.date,
    this.km = 0,
    this.kind = 'service',
    this.cost = 0,
    this.garage,
    this.note,
    this.done = true,
    this.doneAt,
  });

  static const kinds = ['service', 'oil', 'tyres', 'brakes', 'battery', 'repair', 'accident', 'wash', 'other'];

  factory Maintenance.fromMap(Map<String, Object?> m) => Maintenance(
        id: m['id'] as int?,
        vehicleId: m['vehicle_id'] as int,
        plate: m['plate'] as String?,
        date: DateTime.parse(m['date'] as String),
        km: _i(m['km']),
        kind: (m['kind'] as String?) ?? 'service',
        cost: _d(m['cost']),
        garage: m['garage'] as String?,
        note: m['note'] as String?,
        done: (m['done'] as int? ?? 1) == 1,
        doneAt: _dt(m['done_at']),
      );

  Map<String, Object?> toMap() => {
        'vehicle_id': vehicleId,
        'date': date.toIso8601String(),
        'km': km,
        'kind': kind,
        'cost': cost,
        'garage': _s(garage),
        'note': _s(note),
        'done': done ? 1 : 0,
        'done_at': doneAt?.toIso8601String(),
      };
}

/// A season with higher (or lower) prices, e.g. Ramadan, Eid or summer:
/// rental days inside it cost [pct] percent more (less when negative).
class Season {
  int? id;
  String name;
  DateTime from;
  DateTime to;
  double pct;

  Season({this.id, required this.name, required this.from, required this.to, this.pct = 0});

  /// Whether [day] falls inside the season (both ends included).
  bool covers(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return !d.isBefore(DateTime(from.year, from.month, from.day)) && !d.isAfter(DateTime(to.year, to.month, to.day));
  }

  factory Season.fromMap(Map<String, Object?> m) => Season(
        id: m['id'] as int?,
        name: m['name'] as String,
        from: DateTime.parse(m['date_from'] as String),
        to: DateTime.parse(m['date_to'] as String),
        pct: _d(m['pct']),
      );

  Map<String, Object?> toMap() =>
      {'name': name, 'date_from': from.toIso8601String(), 'date_to': to.toIso8601String(), 'pct': pct};
}

class PurchaseItem {
  int? productId;
  String name;
  double qty;
  double cost;

  PurchaseItem({this.productId, required this.name, required this.qty, required this.cost});

  double get total => qty * cost;

  factory PurchaseItem.fromMap(Map<String, Object?> m) => PurchaseItem(
      productId: m['product_id'] as int?, name: m['name'] as String, qty: _d(m['qty']), cost: _d(m['cost']));

  Map<String, Object?> toMap() => {'product_id': productId, 'name': name, 'qty': qty, 'cost': cost};
}

/// A bill from a supplier: spare parts, oils, filters, tyres.
class Purchase {
  int? id;
  DateTime date;
  int? partyId;
  String? partyName;
  double total;
  double paid;
  String? note;
  List<PurchaseItem> items;

  Purchase({
    this.id,
    required this.date,
    this.partyId,
    this.partyName,
    required this.total,
    required this.paid,
    this.note,
    this.items = const [],
  });

  factory Purchase.fromMap(Map<String, Object?> m, List<PurchaseItem> items) => Purchase(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        total: _d(m['total']),
        paid: _d(m['paid']),
        note: m['note'] as String?,
        items: items,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'party_id': partyId,
        'total': total,
        'paid': paid,
        'note': note,
      };
}

/// A running cost: rent, electricity, salaries, tools, equipment repairs.
class Expense {
  int? id;
  DateTime date;
  String? category;
  double amount;
  String? note;

  Expense({this.id, required this.date, this.category, required this.amount, this.note});

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        category: m['category'] as String?,
        amount: _d(m['amount']),
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'category': category,
        'amount': amount,
        'note': note,
      };
}

class Report {
  final int count;
  final double sales, tax, discount, collected, cogs, gross, expenses, purchases;
  final double receivable, payable, stockCost, stockValue;
  final List<(String, double, double)> top;
  final List<(String, double)> expenseByCategory;

  const Report({
    required this.count,
    required this.sales,
    required this.tax,
    required this.discount,
    required this.collected,
    required this.cogs,
    required this.gross,
    required this.expenses,
    required this.purchases,
    required this.receivable,
    required this.payable,
    required this.stockCost,
    required this.stockValue,
    required this.top,
    required this.expenseByCategory,
  });

  double get net => gross - expenses;
}

/// A member of the company's staff: who rents cars out at the counter,
/// delivers and collects them, or looks after the fleet. Staff may earn a
/// commission on the contracts they make.
class Staff {
  int? id;
  String name;
  String? phone;
  double commission;
  bool active;

  /// manager, agent, driver, mechanic, washer, accountant or other.
  String role;

  /// Monthly salary, shown in the staff report.
  double salary;

  /// Working days (DateTime.monday..sunday) and hours ('HH:mm').
  List<int> days;
  String from;
  String to;

  Staff({
    this.id,
    required this.name,
    this.phone,
    this.commission = 0,
    this.active = true,
    this.role = 'agent',
    this.salary = 0,
    List<int>? days,
    this.from = '08:00',
    this.to = '20:00',
  }) : days = days ?? const [1, 2, 3, 4, 6, 7];

  bool get isDriver => role == 'driver';

  /// Rents cars out: a counter agent or a manager.
  bool get isAgent => role == 'agent' || role == 'manager';

  static const roles = ['manager', 'agent', 'driver', 'mechanic', 'washer', 'accountant', 'other'];

  factory Staff.fromMap(Map<String, Object?> m) => Staff(
        id: m['id'] as int?,
        name: m['name'] as String,
        phone: m['phone'] as String?,
        commission: _d(m['commission']),
        active: (m['active'] as int? ?? 1) == 1,
        role: m['role'] as String? ?? 'agent',
        salary: _d(m['salary']),
        days: [
          for (final p in ((m['days'] as String?) ?? '1,2,3,4,6,7').split(','))
            if (int.tryParse(p) != null) int.parse(p)
        ],
        from: m['hours_from'] as String? ?? '08:00',
        to: m['hours_to'] as String? ?? '20:00',
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'phone': phone,
        'commission': commission,
        'active': active ? 1 : 0,
        'role': role,
        'salary': salary,
        'days': days.join(','),
        'hours_from': from,
        'hours_to': to,
      };
}

/// A driver's trip: a car delivered to the customer's address, collected
/// from it, moved between branches, or taken to the workshop.
class Appointment {
  int? id;
  DateTime start;
  int minutes;
  int? partyId;
  String name;
  String? phone;
  String? email;

  /// Where to deliver or collect the car.
  String? address;
  int? staffId;
  String? staffName;

  /// The car, and the contract the trip is for.
  int? vehicleId;
  String? plate;
  int? contractId;

  /// booked, confirmed, done, cancelled or no_show.
  String status;

  /// What the trip is for, e.g. "airport arrivals, flight SV 1020".
  String? note;
  bool reminded;

  /// delivery, collection, transfer (between branches) or service (to the workshop).
  String kind;

  Appointment({
    this.id,
    required this.start,
    this.minutes = 60,
    this.partyId,
    required this.name,
    this.phone,
    this.email,
    this.address,
    this.staffId,
    this.staffName,
    this.vehicleId,
    this.plate,
    this.contractId,
    this.status = 'booked',
    this.note,
    this.reminded = false,
    this.kind = 'delivery',
  });

  DateTime get end => start.add(Duration(minutes: minutes));

  /// Still to happen.
  bool get open => status == 'booked' || status == 'confirmed';


  static const statuses = ['booked', 'confirmed', 'done', 'cancelled', 'no_show'];
  static const kinds = ['delivery', 'collection', 'transfer', 'service'];

  factory Appointment.fromMap(Map<String, Object?> m) => Appointment(
        id: m['id'] as int?,
        start: DateTime.parse(m['start'] as String),
        minutes: m['minutes'] as int? ?? 60,
        partyId: m['party_id'] as int?,
        name: m['name'] as String? ?? '',
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        address: m['address'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        vehicleId: m['vehicle_id'] as int?,
        plate: m['plate'] as String?,
        contractId: m['contract_id'] as int?,
        status: m['status'] as String? ?? 'booked',
        note: m['note'] as String?,
        reminded: (m['reminded'] as int? ?? 0) == 1,
        kind: m['kind'] as String? ?? 'delivery',
      );

  Map<String, Object?> toMap() => {
        'start': start.toIso8601String(),
        'minutes': minutes,
        'party_id': partyId,
        'name': name,
        'phone': phone,
        'email': email,
        'address': _s(address),
        'staff_id': staffId,
        'vehicle_id': vehicleId,
        'contract_id': contractId,
        'status': status,
        'note': note,
        'reminded': reminded ? 1 : 0,
        'kind': kind,
      };
}

/// One staff member's work in a period: lines, net sales and commission.
class StaffCommission {
  final int staffId;
  final String name;
  final double services, net, commission;
  const StaffCommission(this.staffId, this.name, this.services, this.net, this.commission);
}

/// The counts on the home screen.
class BoardCounts {
  /// Cars ready to rent, out on rent, reserved for later, in the workshop
  /// or out of service, and the whole fleet.
  final int available, rented, reserved, maintenance, fleet;

  /// Cars due back today, and overdue.
  final int dueToday, overdue;

  /// Reservations starting today, and cars needing attention (papers or service).
  final int pickupsToday, alerts;
  final double revenueToday;

  const BoardCounts({
    this.available = 0,
    this.rented = 0,
    this.reserved = 0,
    this.maintenance = 0,
    this.fleet = 0,
    this.dueToday = 0,
    this.overdue = 0,
    this.pickupsToday = 0,
    this.alerts = 0,
    this.revenueToday = 0,
  });

  /// Share of the fleet out on rent, 0..1.
  double get utilisation => fleet == 0 ? 0 : rented / fleet;
}
