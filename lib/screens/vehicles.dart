import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../widgets.dart';
import 'contract_form.dart';
import 'contracts.dart';
import 'fleet_ops.dart';

/// Makes most fleets in the region have, offered as you type.
const commonMakes = [
  'Toyota', 'Hyundai', 'Nissan', 'Kia', 'Ford', 'Chevrolet', 'GMC', 'Honda', 'Lexus', 'Mitsubishi', 'Mazda',
  'Isuzu', 'Suzuki', 'Mercedes-Benz', 'BMW', 'Audi', 'Volkswagen', 'Land Rover', 'Jeep', 'Dodge', 'Chrysler',
  'Cadillac', 'Infiniti', 'Genesis', 'Peugeot', 'Renault', 'MG', 'Changan', 'Geely', 'Chery', 'Haval', 'Jetour',
  'Porsche', 'Volvo', 'Subaru', 'Tesla',
];

/// A card line for a car: make and model, category, gearbox and seats.
String vehicleLine(Vehicle v) => [
      v.title,
      tr('cat_${v.category}'),
      tr('gear_${v.transmission}'),
      '${v.seats} ${tr('seats')}',
      if ((v.color ?? '').isNotEmpty) v.color!,
    ].where((x) => x.isNotEmpty).join('  ·  ');

/// The car's prices as one line: "150 / day · 900 / week · 3,000 / month".
String ratesLine(Vehicle v) => [
      if (v.rateDay > 0) '${app.money(v.rateDay)} / ${tr('day')}',
      if (v.rateWeek > 0) '${app.money(v.rateWeek)} / ${tr('week')}',
      if (v.rateMonth > 0) '${app.money(v.rateMonth)} / ${tr('month')}',
    ].join('  ·  ');

/// The car's plate in a box, like the real one.
class PlateChip extends StatelessWidget {
  const PlateChip(this.plate, {super.key, this.big = false});
  final String plate;
  final bool big;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: big ? 12 : 8, vertical: big ? 4 : 2),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Colors.black87, width: big ? 2 : 1.4),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(plate.isEmpty ? '—' : plate,
            textDirection: TextDirection.ltr,
            style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
                fontSize: big ? 20 : 14,
                letterSpacing: 1.2,
                fontFamily: 'Cairo')),
      );
}

/// Chooses a car for a rental from [from] to [to]: cars free for those
/// dates first; cars booked, in the workshop or out of service are shown
/// with the reason and can't be chosen.
Future<Vehicle?> pickVehicle(BuildContext context, {DateTime? from, DateTime? to, int? exceptContract}) {
  return showModalBottomSheet<Vehicle>(
    context: context,
    isScrollControlled: true,
    builder: (_) => FractionallySizedBox(
        heightFactor: 0.85, child: _VehiclePicker(from: from, to: to, exceptContract: exceptContract)),
  );
}

class _VehiclePicker extends StatefulWidget {
  const _VehiclePicker({this.from, this.to, this.exceptContract});
  final DateTime? from, to;
  final int? exceptContract;

  @override
  State<_VehiclePicker> createState() => _VehiclePickerState();
}

class _VehiclePickerState extends State<_VehiclePicker> {
  final _q = TextEditingController();
  List<(Vehicle, String?)> _items = [];
  String? _category;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cars = await Db.vehicles(q: _q.text.trim());
    final from = widget.from ?? DateTime.now();
    final to = widget.to ?? from.add(const Duration(days: 1));
    final out = <(Vehicle, String?)>[];
    for (final v in cars) {
      if (_category != null && v.category != _category) continue;
      String? why;
      if (v.status != 'available') {
        why = tr('vs_${v.status}');
      } else {
        final c = await Db.clashFor(v.id!, from, to, except: widget.exceptContract);
        if (c != null) why = '${tr('cs_${c.status}')} #${c.ticket} · ${app.date(c.outAt)} → ${app.date(c.dueAt)}';
      }
      out.add((v, why));
    }
    out.sort((a, b) => (a.$2 == null ? 0 : 1).compareTo(b.$2 == null ? 0 : 1));
    if (mounted) setState(() => _items = out);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _q,
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_vehicle')),
              onChanged: (_) => _load(),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: tr('new_vehicle'),
            icon: const Icon(Icons.add_rounded),
            onPressed: () async {
              final v = await Navigator.push<Vehicle>(
                  context, MaterialPageRoute(builder: (_) => VehicleForm(vehicle: Vehicle(plate: _q.text.trim()))));
              if (v != null && context.mounted) Navigator.pop(context, v);
            },
          ),
        ]),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          for (final c in [null, ...Vehicle.categories])
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: ChoiceChip(
                label: Text(c == null ? tr('all') : tr('cat_$c')),
                selected: _category == c,
                onSelected: (_) {
                  setState(() => _category = c);
                  _load();
                },
              ),
            ),
        ]),
      ),
      Expanded(
        child: _items.isEmpty
            ? Empty(icon: Icons.directions_car_filled_rounded, message: tr('no_vehicles'))
            : ListView(children: [
                for (final (v, why) in _items)
                  ListTile(
                    enabled: why == null,
                    leading: PlateChip(v.plate),
                    title: Text(v.title.isEmpty ? v.plate : v.title),
                    subtitle: Text(why ?? [tr('cat_${v.category}'), ratesLine(v)].where((x) => x.isNotEmpty).join('  ·  '),
                        style: TextStyle(color: why == null ? null : cs.error)),
                    trailing: why == null ? const Icon(Icons.check_circle_outline_rounded, color: Color(0xFF2E7D32)) : null,
                    onTap: why == null ? () => Navigator.pop(context, v) : null,
                  ),
              ]),
      ),
    ]);
  }
}

/// The fleet: every car with where it is now, found by plate or model, and
/// filtered by available, rented, reserved, in the workshop, out of
/// service, or needing attention (papers expiring, service due).
class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({super.key, this.state, this.attention = false});
  final String? state;
  final bool attention;

  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}

class _VehiclesScreenState extends State<VehiclesScreen> {
  final _q = TextEditingController();
  List<Vehicle>? _all;
  late String? _state = widget.attention ? 'attention' : widget.state;

  @override
  void initState() {
    super.initState();
    Db.contractsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Db.contractsChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final items = await Db.vehicles(q: _q.text.trim());
    if (mounted) setState(() => _all = items);
  }

  Future<void> _open(Vehicle v) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => VehicleScreen(id: v.id!)));
    _load();
  }

  List<Vehicle> get _shown {
    final all = _all ?? [];
    if (_state == null) return all;
    if (_state == 'attention') return all.where((v) => v.needsAttention).toList();
    return all.where((v) => v.state == _state).toList();
  }

  int _count(String? s) {
    final all = _all ?? [];
    if (s == null) return all.length;
    if (s == 'attention') return all.where((v) => v.needsAttention).length;
    return all.where((v) => v.state == s).length;
  }

  @override
  Widget build(BuildContext context) {
    final items = _all == null ? null : _shown;
    final cs = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      appBar: BlueBar(title: Text(tr('vehicles'))),
      floatingActionButton: FloatingActionButton(
        tooltip: tr('new_vehicle'),
        onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const VehicleForm()));
          _load();
        },
        child: const Icon(Icons.add_rounded),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _q,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_vehicle')),
            onChanged: (_) => _load(),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(children: [
            for (final s in [null, 'available', 'rented', 'reserved', 'maintenance', 'out', 'attention'])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: ChoiceChip(
                  avatar: s == null
                      ? null
                      : Icon(s == 'attention' ? Icons.warning_amber_rounded : carStateIcons[s],
                          size: 16, color: s == 'attention' ? cs.error : carStateColors[s]),
                  label: Text('${s == null ? tr('all') : (s == 'attention' ? tr('needs_attention') : tr('vs_$s'))} (${_count(s)})'),
                  selected: _state == s,
                  onSelected: (_) => setState(() => _state = s),
                ),
              ),
          ]),
        ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Empty(icon: Icons.directions_car_filled_rounded, message: tr('no_vehicles'))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: GridView.builder(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 88),
                        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: width > 700 ? 420 : 600,
                          mainAxisExtent: 150,
                        ),
                        itemCount: items.length,
                        itemBuilder: (context, i) => _CarCard(items[i], onTap: () => _open(items[i])),
                      ),
                    ),
        ),
      ]),
    );
  }
}

class _CarCard extends StatelessWidget {
  const _CarCard(this.v, {required this.onTap});
  final Vehicle v;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final overdue = v.contractStatus == 'open' && v.dueAt != null && v.dueAt!.isBefore(DateTime.now());
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.directions_car_filled_rounded, size: 40, color: carStateColors[v.state]),
              const SizedBox(height: 4),
              PlateChip(v.plate),
            ]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Row(children: [
                  Expanded(
                    child: Text(v.title.isEmpty ? v.plate : v.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  if (v.needsAttention) Icon(Icons.warning_amber_rounded, size: 18, color: cs.error),
                ]),
                Text([tr('cat_${v.category}'), tr('gear_${v.transmission}'), '${v.seats} ${tr('seats')}'].join('  ·  '),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: cs.outline)),
                if (v.rateDay > 0)
                  Text('${app.money(v.rateDay)} / ${tr('day')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: cs.primary, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Row(children: [
                  Flexible(child: CarStatePill(overdue ? 'rented' : v.state)),
                  if (v.rentedTo != null && v.contractStatus != null) ...[
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${v.rentedTo}${v.dueAt == null ? '' : ' · ${app.date(v.dueAt!)}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: overdue ? cs.error : cs.outline),
                      ),
                    ),
                  ],
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Adds or edits a fleet car: its details, prices, kilometres included per
/// day, deposit, branch, papers and next service.
class VehicleForm extends StatefulWidget {
  const VehicleForm({super.key, this.vehicle});
  final Vehicle? vehicle;

  @override
  State<VehicleForm> createState() => _VehicleFormState();
}

class _VehicleFormState extends State<VehicleForm> {
  final _form = GlobalKey<FormState>();
  late final Vehicle v = widget.vehicle ?? Vehicle(plate: '', kmDay: app.get('km_day').isEmpty ? 300 : int.tryParse(app.get('km_day')) ?? 300);
  late final _plate = TextEditingController(text: v.plate);
  late final _vin = TextEditingController(text: v.vin ?? '');
  late final _make = TextEditingController(text: v.make ?? '');
  late final _model = TextEditingController(text: v.model ?? '');
  late final _year = TextEditingController(text: v.year == null ? '' : '${v.year}');
  late final _color = TextEditingController(text: v.color ?? '');
  late final _seats = TextEditingController(text: numText(v.seats));
  late final _tank = TextEditingController(text: numText(v.tank));
  late final _km = TextEditingController(text: numText(v.mileage));
  late final _day = TextEditingController(text: numText(v.rateDay));
  late final _week = TextEditingController(text: numText(v.rateWeek));
  late final _month = TextEditingController(text: numText(v.rateMonth));
  late final _kmDay = TextEditingController(text: numText(v.kmDay));
  late final _extraKm = TextEditingController(text: numText(v.extraKm));
  late final _deposit = TextEditingController(text: numText(v.deposit));
  late final _nextKm = TextEditingController(text: numText(v.nextServiceKm ?? 0));
  late final _price = TextEditingController(text: numText(v.purchasePrice));
  late final _note = TextEditingController(text: v.note ?? '');
  late String? _fuel = v.fuel;
  late String _category = v.category;
  late String _gear = v.transmission;
  late String _status = v.status;
  late String? _branch = v.branch;
  late DateTime? _nextDate = v.nextServiceDate;
  late DateTime? _ins = v.insuranceExpiry;
  late DateTime? _reg = v.registrationExpiry;
  late DateTime? _insp = v.inspectionExpiry;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final other = await Db.vehicleByPlate(_plate.text, except: v.id);
    if (other != null && mounted) {
      toast(context, tr('plate_exists').replaceAll('{car}', other.title));
      return;
    }
    int n(TextEditingController c) => (parseNum(c.text) ?? 0).round();
    double m(TextEditingController c) => (parseNum(c.text) ?? 0).toDouble();
    v
      ..plate = _plate.text.trim().toUpperCase()
      ..vin = _vin.text.trim()
      ..make = _make.text.trim()
      ..model = _model.text.trim()
      ..year = int.tryParse(_year.text.trim())
      ..color = _color.text.trim()
      ..category = _category
      ..transmission = _gear
      ..seats = n(_seats) > 0 ? n(_seats) : 5
      ..fuel = _fuel
      ..tank = m(_tank) > 0 ? m(_tank) : 50
      ..mileage = n(_km)
      ..rateDay = m(_day)
      ..rateWeek = m(_week)
      ..rateMonth = m(_month)
      ..kmDay = n(_kmDay)
      ..extraKm = m(_extraKm)
      ..deposit = m(_deposit)
      ..status = _status
      ..branch = _branch
      ..insuranceExpiry = _ins
      ..registrationExpiry = _reg
      ..inspectionExpiry = _insp
      ..nextServiceKm = n(_nextKm) > 0 ? n(_nextKm) : null
      ..nextServiceDate = _nextDate
      ..purchasePrice = m(_price)
      ..note = _note.text.trim();
    await Db.saveVehicle(v);
    if (mounted) Navigator.pop(context, v);
  }

  Future<void> _delete() async {
    if (v.contractStatus != null) {
      toast(context, tr('car_has_contract'));
      return;
    }
    if (!await confirm(context, tr('confirm_delete'))) return;
    await Db.deleteVehicle(v.id!);
    if (mounted) Navigator.pop(context);
  }

  Widget _head(String text) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
      );

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12, width: 12);
    final year = DateTime.now().year;
    final soon = DateTime.now().add(Duration(days: app.expiryWarnDays));
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr(v.id == null ? 'new_vehicle' : 'edit_vehicle')),
        actions: [if (v.id != null) IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete)],
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          TextFormField(
            controller: _plate,
            autofocus: v.id == null && v.plate.isEmpty,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(labelText: tr('plate'), prefixIcon: const Icon(Icons.pin_rounded), hintText: 'ABC 1234'),
            validator: (x) => (x ?? '').trim().isEmpty ? tr('required') : null,
          ),
          gap,
          Row(children: [
            Expanded(
              child: Autocomplete<String>(
                initialValue: TextEditingValue(text: _make.text),
                optionsBuilder: (x) =>
                    x.text.isEmpty ? const [] : commonMakes.where((m) => m.toLowerCase().startsWith(x.text.toLowerCase())),
                onSelected: (x) => _make.text = x,
                fieldViewBuilder: (context, ctl, focus, onSubmit) => TextFormField(
                  controller: ctl,
                  focusNode: focus,
                  decoration: InputDecoration(labelText: tr('make')),
                  onChanged: (x) => _make.text = x,
                ),
              ),
            ),
            gap,
            Expanded(child: TextFormField(controller: _model, decoration: InputDecoration(labelText: tr('model')))),
          ]),
          gap,
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: _year,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: tr('year')),
                validator: (x) {
                  if ((x ?? '').trim().isEmpty) return null;
                  final y = int.tryParse(x!.trim());
                  return y == null || y < 1950 || y > year + 1 ? tr('invalid') : null;
                },
              ),
            ),
            gap,
            Expanded(child: TextFormField(controller: _color, decoration: InputDecoration(labelText: tr('color')))),
          ]),
          gap,
          TextFormField(
            controller: _vin,
            textCapitalization: TextCapitalization.characters,
            maxLength: 17,
            decoration: InputDecoration(labelText: tr('vin'), counterText: ''),
            validator: (x) {
              final t = (x ?? '').trim();
              if (t.isEmpty) return null;
              return RegExp(r'^[A-HJ-NPR-Za-hj-npr-z0-9]{17}$').hasMatch(t) ? null : tr('bad_vin');
            },
          ),
          gap,
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _category,
                decoration: InputDecoration(labelText: tr('car_category')),
                items: [for (final c in Vehicle.categories) DropdownMenuItem(value: c, child: Text(tr('cat_$c')))],
                onChanged: (x) => setState(() => _category = x ?? _category),
              ),
            ),
            gap,
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _gear,
                decoration: InputDecoration(labelText: tr('transmission')),
                items: [for (final g in Vehicle.transmissions) DropdownMenuItem(value: g, child: Text(tr('gear_$g')))],
                onChanged: (x) => setState(() => _gear = x ?? _gear),
              ),
            ),
          ]),
          gap,
          Row(children: [
            Expanded(child: NumField(controller: _seats, label: tr('seats'))),
            gap,
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _fuel,
                decoration: InputDecoration(labelText: tr('fuel_type')),
                items: [for (final f in Vehicle.fuels) DropdownMenuItem(value: f, child: Text(tr('fuel_$f')))],
                onChanged: (x) => setState(() => _fuel = x),
              ),
            ),
            gap,
            Expanded(child: NumField(controller: _tank, label: tr('tank_litres'))),
          ]),
          gap,
          NumField(controller: _km, label: '${tr('mileage')} (${tr('km')})'),
          _head(tr('prices')),
          Row(children: [
            Expanded(child: NumField(controller: _day, label: tr('rate_day'))),
            gap,
            Expanded(child: NumField(controller: _week, label: tr('rate_week'))),
            gap,
            Expanded(child: NumField(controller: _month, label: tr('rate_month'))),
          ]),
          gap,
          Row(children: [
            Expanded(child: NumField(controller: _kmDay, label: tr('km_per_day'))),
            gap,
            Expanded(child: NumField(controller: _extraKm, label: tr('extra_km_price'))),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(tr('km_per_day_hint'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
          ),
          gap,
          NumField(controller: _deposit, label: tr('deposit')),
          _head(tr('status_and_branch')),
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _status,
                decoration: InputDecoration(labelText: tr('car_status')),
                items: [for (final s in Vehicle.statuses) DropdownMenuItem(value: s, child: Text(tr('vs_$s')))],
                onChanged: (x) => setState(() => _status = x ?? _status),
              ),
            ),
            if (app.branches.isNotEmpty) ...[
              gap,
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: app.branches.contains(_branch) ? _branch : null,
                  decoration: InputDecoration(labelText: tr('branch')),
                  items: [for (final b in app.branches) DropdownMenuItem(value: b, child: Text(b))],
                  onChanged: (x) => setState(() => _branch = x),
                ),
              ),
            ],
          ]),
          _head(tr('papers')),
          Row(children: [
            Expanded(
              child: DateButton(
                  label: tr('paper_insurance'),
                  value: _ins,
                  warn: _ins != null && _ins!.isBefore(soon),
                  onChanged: (d) => setState(() => _ins = d)),
            ),
            gap,
            Expanded(
              child: DateButton(
                  label: tr('paper_registration'),
                  value: _reg,
                  warn: _reg != null && _reg!.isBefore(soon),
                  onChanged: (d) => setState(() => _reg = d)),
            ),
          ]),
          gap,
          DateButton(
              label: tr('paper_inspection'),
              value: _insp,
              warn: _insp != null && _insp!.isBefore(soon),
              onChanged: (d) => setState(() => _insp = d)),
          _head(tr('next_service')),
          Row(children: [
            Expanded(child: NumField(controller: _nextKm, label: '${tr('at_km')} (${tr('km')})')),
            gap,
            Expanded(child: DateButton(label: tr('date'), value: _nextDate, onChanged: (d) => setState(() => _nextDate = d))),
          ]),
          gap,
          NumField(controller: _price, label: tr('purchase_price')),
          gap,
          TextFormField(controller: _note, maxLines: 2, decoration: InputDecoration(labelText: tr('note'))),
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check_rounded), label: Text(tr('save'))),
        ]),
      ),
    );
  }
}

/// One car: where it is now, its prices and papers, its contracts, its
/// services and repairs, its fines, and what it earned and cost.
class VehicleScreen extends StatefulWidget {
  const VehicleScreen({super.key, required this.id});
  final int id;

  @override
  State<VehicleScreen> createState() => _VehicleScreenState();
}

class _VehicleScreenState extends State<VehicleScreen> {
  Vehicle? _v;
  List<Contract> _contracts = [];
  List<Maintenance> _work = [];
  List<Fine> _fines = [];
  ({int contracts, double days, double revenue, double maintenance})? _stats;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final v = await Db.vehicle(widget.id);
    if (v == null) return;
    final contracts = await Db.contracts(vehicleId: v.id, limit: 200);
    final work = await Db.maintenance(vehicleId: v.id);
    final fines = await Db.fines(vehicleId: v.id);
    final stats = await Db.vehicleStats(v.id!);
    if (mounted) {
      setState(() {
        _v = v;
        _contracts = contracts.where((c) => !c.cancelled).toList();
        _work = work;
        _fines = fines;
        _stats = stats;
      });
    }
  }

  Future<void> _go(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final v = _v;
    final cs = Theme.of(context).colorScheme;
    if (v == null) return Scaffold(appBar: BlueBar(), body: const Center(child: CircularProgressIndicator()));
    final st = _stats;
    final current = _contracts.where((c) => c.live).toList();
    final expiring = v.expiring(app.expiryWarnDays);
    return Scaffold(
      appBar: BlueBar(
        title: Text(v.plate),
        actions: [
          IconButton(
            tooltip: tr('edit'),
            icon: const Icon(Icons.edit_rounded),
            onPressed: () => _go(VehicleForm(vehicle: v)),
          ),
        ],
      ),
      floatingActionButton: v.status != 'available'
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _go(ContractForm(vehicle: v)),
              icon: const Icon(Icons.post_add_rounded),
              label: Text(tr('new_contract')),
            ),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                PlateChip(v.plate, big: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(v.title.isEmpty ? '-' : v.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                ),
                CarStatePill(v.state),
              ]),
              const SizedBox(height: 12),
              KV(tr('car_category'), '${tr('cat_${v.category}')}  ·  ${tr('gear_${v.transmission}')}  ·  ${v.seats} ${tr('seats')}'),
              if ((v.color ?? '').isNotEmpty) KV(tr('color'), v.color!),
              if ((v.vin ?? '').isNotEmpty) KV(tr('vin'), v.vin!),
              if (v.fuel != null) KV(tr('fuel_type'), '${tr('fuel_${v.fuel}')}  ·  ${app.number(v.tank)} ${tr('litre')}'),
              KV(tr('mileage'), '${app.number(v.mileage)}\u00A0${tr('km')}'),
              if ((v.branch ?? '').isNotEmpty) KV(tr('branch'), v.branch!),
              const Divider(),
              if (v.rateDay > 0) KV(tr('rate_day'), app.money(v.rateDay), bold: true),
              if (v.rateWeek > 0) KV(tr('rate_week'), app.money(v.rateWeek)),
              if (v.rateMonth > 0) KV(tr('rate_month'), app.money(v.rateMonth)),
              KV(tr('km_per_day'),
                  v.kmDay > 0 ? '${app.number(v.kmDay)}\u00A0${tr('km')}  ·  ${app.money(v.extraKm)} / ${tr('km')}' : tr('unlimited')),
              if (v.deposit > 0) KV(tr('deposit'), app.money(v.deposit)),
              const Divider(),
              for (final (k, d) in [
                ('insurance', v.insuranceExpiry),
                ('registration', v.registrationExpiry),
                ('inspection', v.inspectionExpiry),
              ])
                if (d != null)
                  KV(tr('paper_$k'), app.date(d),
                      color: expiring.any((e) => e.$1 == k) ? cs.error : null, bold: expiring.any((e) => e.$1 == k)),
              if (v.nextServiceKm != null || v.nextServiceDate != null)
                KV(
                  tr('next_service'),
                  [
                    if (v.nextServiceKm != null) '${app.number(v.nextServiceKm!)}\u00A0${tr('km')}',
                    if (v.nextServiceDate != null) app.date(v.nextServiceDate!),
                  ].join('  ·  '),
                  color: v.serviceDue() ? cs.error : null,
                  bold: v.serviceDue(),
                ),
              if ((v.note ?? '').isNotEmpty) KV(tr('note'), v.note!),
            ]),
          ),
        ),
        if (st != null)
          Row(children: [
            _Figure(tr('contracts'), '${st.contracts}', Icons.assignment_rounded),
            _Figure(tr('days_rented'), app.number(st.days.round()), Icons.calendar_month_rounded),
            _Figure(tr('revenue'), app.money(st.revenue), Icons.payments_rounded),
            _Figure(tr('maintenance_cost'), app.money(st.maintenance), Icons.build_rounded),
          ]),
        Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.build_rounded),
            label: Text(tr('add_maintenance')),
            onPressed: () => _go(MaintenanceForm(vehicle: v)),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.local_police_rounded),
            label: Text(tr('add_fine')),
            onPressed: () => _go(FineForm(vehicle: v)),
          ),
        ]),
        if (current.isNotEmpty) SectionTitle(tr('current_contract')),
        for (final c in current) ContractTile(c, onTap: () => _go(ContractScreen(id: c.id!))),
        SectionTitle(tr('maintenance')),
        if (_work.isEmpty) Empty(icon: Icons.build_circle_rounded, message: tr('no_maintenance')),
        for (final m in _work) MaintenanceTile(m, onTap: () => _go(MaintenanceForm(vehicle: v, record: m))),
        if (_fines.isNotEmpty) ...[
          SectionTitle(tr('fines')),
          for (final f in _fines) FineTile(f, onTap: () => _go(FineForm(fine: f))),
        ],
        SectionTitle(tr('rental_history')),
        if (_contracts.where((c) => !c.live).isEmpty) Empty(icon: Icons.history_rounded, message: tr('no_history')),
        for (final c in _contracts.where((c) => !c.live)) ContractTile(c, onTap: () => _go(ContractScreen(id: c.id!))),
      ]),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value, this.icon);
  final String label, value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: Column(children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              FittedBox(child: Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
              Text(label, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11)),
            ]),
          ),
        ),
      );
}
