import 'app_state.dart';
import 'db.dart';
import 'models.dart';

/// A Saudi VAT registration number: 15 digits that start and end with 3.
bool validSaudiVat(String? v) => RegExp(r'^3\d{13}3$').hasMatch((v ?? '').trim());

DateTime _at(DateTime day, String hhmm) {
  final parts = hhmm.split(':');
  final h = int.tryParse(parts.first) ?? 0;
  final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return DateTime(day.year, day.month, day.day, h, m);
}

/// Whether [start]..[start]+[minutes] falls on the staff member's working day and hours.
bool withinHours(Staff s, DateTime start, int minutes) {
  if (!s.days.contains(start.weekday)) return false;
  final from = _at(start, s.from);
  var to = _at(start, s.to);
  if (!to.isAfter(from)) to = to.add(const Duration(days: 1)); // hours past midnight
  final end = start.add(Duration(minutes: minutes));
  return !start.isBefore(from) && !end.isAfter(to);
}

/// The staff member who makes a contract when nobody chooses: the main one.
Future<Staff?> defaultStaff() async {
  final list = await Db.staff();
  if (list.isEmpty) return null;
  return list.where((d) => d.id == app.mainStaffId).firstOrNull ?? list.first;
}

/// "Per day", "Once" or "Part" in the app's language.
String kindName(String? k) => k == null ? '' : tr('kind_$k');

/// One line of what a rental costs: the rent itself (by month, week and
/// day), a season's surcharge, kilometres over the allowance, late hours,
/// fuel, an extra, a fee or a damage.
class Charge {
  /// rent, season, km, late, fuel, daily, once, damage or other.
  final String kind;
  final String name;
  final double qty;
  final double price;
  final double cost;
  final String? note;
  final int? productId;

  const Charge(this.kind, this.name, this.qty, this.price, {this.cost = 0, this.note, this.productId});

  double get total => r2(qty * price);

  SaleItem toItem({Staff? staff}) => SaleItem(
        productId: productId,
        name: name,
        qty: qty,
        price: price,
        cost: cost,
        kind: kind,
        note: note,
        staffId: staff?.id,
        commissionPct: staff?.commission ?? 0,
      );
}

/// How long a rental from [from] to [to] is: (days, extra hours). A day is
/// 24 hours from the time the car went out. Up to [grace] hours over the
/// last full day are free; from [fullDayAfter] hours over, a whole day is
/// charged; in between, each started hour is charged. Always at least a day.
(int, int) rentalPeriod(DateTime from, DateTime to, {int? grace, int? fullDayAfter}) {
  final g = grace ?? app.graceHours;
  final full = fullDayAfter ?? app.fullDayHours;
  final minutes = to.difference(from).inMinutes;
  if (minutes <= 24 * 60) return (1, 0);
  final days = minutes ~/ (24 * 60);
  final rest = minutes % (24 * 60);
  if (rest <= g * 60) return (days, 0);
  final hours = (rest / 60).ceil();
  if (hours >= full) return (days + 1, 0);
  return (days, hours);
}

/// The rent for [days] days at the car's prices, as lines: whole months at
/// the monthly price, whole weeks at the weekly price and the days left at
/// the daily price. A few days never cost more than a week, nor a few weeks
/// more than a month, when those prices are set.
List<(String, int, double)> rentParts(int days, double day, double week, double month) {
  var months = month > 0 ? days ~/ 30 : 0;
  final rest = days - months * 30;
  var weeks = week > 0 ? rest ~/ 7 : 0;
  var d = rest - weeks * 7;
  if (week > 0 && d * day > week) {
    weeks++;
    d = 0;
  }
  if (month > 0 && weeks * week + d * day > month) {
    months++;
    weeks = 0;
    d = 0;
  }
  return [
    if (months > 0) ('month', months, month),
    if (weeks > 0) ('week', weeks, week),
    if (d > 0) ('day', d, day),
  ];
}

/// Everything a contract costs if the car comes back at [at] with [kmIn] on
/// the odometer and [fuelIn] eighths of fuel: (days, late hours, lines).
/// Without [kmIn] and [fuelIn] it is the estimate for the planned period.
(int, int, List<Charge>) contractCharges(
  Contract c, {
  DateTime? at,
  int? kmIn,
  int? fuelIn,
  double tank = 50,
  List<Season> seasons = const [],
  String Function(String)? t,
}) {
  final tt = t ?? tr;
  final end = at ?? c.returnedAt ?? c.dueAt;
  final (days, hours) = rentalPeriod(c.outAt, end);
  final out = <Charge>[];
  // The rent.
  var rent = 0.0;
  for (final (unit, n, price) in rentParts(days, c.rateDay, c.rateWeek, c.rateMonth)) {
    out.add(Charge('rent', '${tt('rent')} (${tt('per_$unit')})', n.toDouble(), price, note: '$n ${tt('${unit}s')}'));
    rent += n * price;
  }
  // Seasons: the days inside each season cost its percent more.
  if (rent > 0 && seasons.isNotEmpty) {
    final perDay = rent / days;
    final inSeason = <Season, int>{};
    for (var i = 0; i < days; i++) {
      final day = c.outAt.add(Duration(days: i));
      final s = seasons.where((s) => s.pct > 0 && s.covers(day)).firstOrNull;
      if (s != null) inSeason[s] = (inSeason[s] ?? 0) + 1;
    }
    for (final e in inSeason.entries) {
      out.add(Charge('season', '${tt('season')}: ${e.key.name} (+${app.number(e.key.pct)}%)', e.value.toDouble(),
          r2(perDay * e.key.pct / 100),
          note: '${e.value} ${tt('days')}'));
    }
  }
  // Late hours past the grace time, at a share of the daily price.
  if (hours > 0 && c.rateDay > 0) {
    out.add(Charge('late', tt('late_hours'), hours.toDouble(), r2(c.rateDay * app.hourlyPct / 100)));
  }
  // Kilometres over the allowance.
  if (kmIn != null && c.kmDay > 0 && c.extraKm > 0) {
    final over = (kmIn - c.kmOut) - c.kmDay * days;
    if (over > 0) {
      out.add(Charge('km', tt('extra_km'), over.toDouble(), c.extraKm,
          note: '${app.number(kmIn - c.kmOut)} / ${app.number(c.kmDay * days)} ${tt('km')}'));
    }
  }
  // Fuel missing, by the litre.
  if (fuelIn != null && fuelIn < c.fuelOut && app.fuelPrice > 0) {
    final litres = (tank * (c.fuelOut - fuelIn) / 8 * 10).roundToDouble() / 10;
    if (litres > 0) {
      out.add(Charge('fuel', tt('fuel_charge'), litres, app.fuelPrice, note: '${c.fuelOut}/8 - $fuelIn/8'));
    }
  }
  // Extras by the day, fees, and damages.
  for (final it in c.items) {
    out.add(Charge(it.kind, it.name, it.daily ? it.qty * days : it.qty, it.price,
        cost: it.cost, productId: it.productId, note: it.daily ? '${app.number(it.qty)} × $days ${tt('days')}' : it.note));
  }
  return (days, hours, out);
}

/// The sum of [lines].
double chargesTotal(List<Charge> lines) => r2(lines.fold(0.0, (a, l) => a + l.total));

/// What stops (or should stop) renting to [p] until [until]: blocked, no
/// licence, licence or ID expired, under the minimum age.
List<String> renterProblems(Party p, DateTime until, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final age = p.ageAt(n);
  return [
    if (p.blocked) 'renter_blocked',
    if ((p.licenceNo ?? '').isEmpty) 'no_licence',
    if (p.licenceExpiry != null && p.licenceExpiry!.isBefore(until)) 'licence_expires',
    if (p.idExpiry != null && p.idExpiry!.isBefore(n)) 'id_expired',
    if (age != null && age < app.minAge) 'under_age',
  ];
}

/// A contract message from the company's own wording in Settings or the
/// built-in one. Fields: {name} {contract} {plate} {car} {store} {out}
/// {due} {total} {deposit} {km}.
String contractMessage(Contract c, {String key = 'contract_msg', double? total}) {
  final template = app.get(key).isEmpty ? tr(key) : app.get(key);
  return template
      .replaceAll('{name}', c.partyName ?? '')
      .replaceAll('{contract}', c.ticket)
      .replaceAll('{plate}', c.plate ?? '')
      .replaceAll('{car}', c.vehicleTitle ?? '')
      .replaceAll('{store}', app.storeName.isEmpty ? tr('app') : app.storeName)
      .replaceAll('{out}', app.dateTime(c.outAt))
      .replaceAll('{due}', app.dateTime(c.dueAt))
      .replaceAll('{total}', total == null ? '' : app.money(total))
      .replaceAll('{deposit}', app.money(c.deposit))
      .replaceAll('{km}', c.kmDay > 0 ? app.number(c.kmDay) : tr('unlimited'))
      .replaceAll(RegExp(r' {2,}'), ' ')
      .trim();
}
