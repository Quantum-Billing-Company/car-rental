import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../widgets.dart';
import 'contracts.dart';
import 'vehicles.dart';

const maintenanceIcons = {
  'service': Icons.miscellaneous_services_rounded,
  'oil': Icons.oil_barrel_rounded,
  'tyres': Icons.tire_repair_rounded,
  'brakes': Icons.album_rounded,
  'battery': Icons.battery_charging_full_rounded,
  'repair': Icons.build_rounded,
  'accident': Icons.car_crash_rounded,
  'wash': Icons.local_car_wash_rounded,
  'other': Icons.more_horiz_rounded,
};

const fineColors = {
  'open': Color(0xFFC62828),
  'charged': Color(0xFF0288D1),
  'paid': Color(0xFF2E7D32),
  'waived': Color(0xFF9E9E9E),
};

/// A service or repair in a list.
class MaintenanceTile extends StatelessWidget {
  const MaintenanceTile(this.m, {super.key, this.onTap, this.showPlate = false});
  final Maintenance m;
  final VoidCallback? onTap;
  final bool showPlate;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      color: m.done ? null : const Color(0xFFEF6C00).withValues(alpha: 0.08),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: (m.done ? cs.primary : const Color(0xFFEF6C00)).withValues(alpha: 0.12),
          child: Icon(maintenanceIcons[m.kind], color: m.done ? cs.primary : const Color(0xFFEF6C00), size: 20),
        ),
        title: Text([if (showPlate && m.plate != null) m.plate!, tr('mk_${m.kind}')].join('  ·  ')),
        subtitle: Text([
          app.date(m.date),
          if (m.km > 0) '${app.number(m.km)}\u00A0${tr('km')}',
          if ((m.garage ?? '').isNotEmpty) m.garage!,
          if (!m.done) tr('in_workshop_now'),
          if ((m.note ?? '').isNotEmpty) m.note!,
        ].join('  ·  '), maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Text(app.money(m.cost), style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }
}

/// Records a service, repair, accident or wash on a car, with its cost.
/// Work still open keeps the car in the workshop, off the rental list.
class MaintenanceForm extends StatefulWidget {
  const MaintenanceForm({super.key, required this.vehicle, this.record});
  final Vehicle vehicle;
  final Maintenance? record;

  @override
  State<MaintenanceForm> createState() => _MaintenanceFormState();
}

class _MaintenanceFormState extends State<MaintenanceForm> {
  late final Maintenance m = widget.record ?? Maintenance(vehicleId: widget.vehicle.id!, date: DateTime.now(), km: widget.vehicle.mileage);
  late final _km = TextEditingController(text: numText(m.km));
  late final _cost = TextEditingController(text: numText(m.cost));
  late final _garage = TextEditingController(text: m.garage ?? '');
  late final _note = TextEditingController(text: m.note ?? '');
  late final _nextKm = TextEditingController();
  late String _kind = m.kind;
  late DateTime _date = m.date;
  late bool _done = m.done;
  DateTime? _nextDate;
  bool _setNext = false;

  bool get _servicing => _kind == 'service' || _kind == 'oil';

  @override
  void initState() {
    super.initState();
    _setNextDefaults();
  }

  void _setNextDefaults() {
    final km = (parseNum(_km.text) ?? 0).round();
    _setNext = widget.record == null && _servicing && (app.serviceKm > 0 || app.serviceMonths > 0);
    _nextKm.text = app.serviceKm > 0 && km > 0 ? numText(km + app.serviceKm) : '';
    final now = DateTime.now();
    _nextDate = app.serviceMonths > 0 ? DateTime(now.year, now.month + app.serviceMonths, now.day) : null;
  }

  Future<void> _save() async {
    if (!_done && widget.vehicle.contractStatus == 'open') {
      toast(context, tr('car_is_out'));
      return;
    }
    m
      ..kind = _kind
      ..date = _date
      ..km = (parseNum(_km.text) ?? 0).round()
      ..cost = (parseNum(_cost.text) ?? 0).toDouble()
      ..garage = _garage.text.trim()
      ..note = _note.text.trim()
      ..done = _done
      ..doneAt = _done ? (m.doneAt ?? DateTime.now()) : null;
    await Db.saveMaintenance(m,
        nextKm: _setNext && _done ? (parseNum(_nextKm.text) ?? 0).round() : null, nextDate: _setNext && _done ? _nextDate : null);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    if (!await confirm(context, tr('confirm_delete'))) return;
    await Db.deleteMaintenance(m.id!);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12, width: 12);
    return Scaffold(
      appBar: BlueBar(
        title: Text('${tr(widget.record == null ? 'add_maintenance' : 'maintenance')} · ${widget.vehicle.plate}'),
        actions: [if (m.id != null) IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete)],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final k in Maintenance.kinds)
            ChoiceChip(
              avatar: Icon(maintenanceIcons[k], size: 18),
              label: Text(tr('mk_$k')),
              selected: _kind == k,
              onSelected: (_) => setState(() {
                _kind = k;
                if (widget.record == null) _setNextDefaults();
              }),
            ),
        ]),
        gap,
        Row(children: [
          Expanded(child: DateButton(label: tr('date'), value: _date, onChanged: (d) => setState(() => _date = d ?? _date))),
          gap,
          Expanded(child: NumField(controller: _km, label: '${tr('mileage')} (${tr('km')})')),
        ]),
        gap,
        Row(children: [
          Expanded(child: NumField(controller: _cost, label: tr('cost'))),
          gap,
          Expanded(child: TextField(controller: _garage, decoration: InputDecoration(labelText: tr('garage')))),
        ]),
        gap,
        TextField(controller: _note, maxLines: 2, decoration: InputDecoration(labelText: tr('work_done'))),
        gap,
        Card(
          margin: EdgeInsets.zero,
          child: SwitchListTile(
            secondary: Icon(_done ? Icons.check_circle_rounded : Icons.build_rounded,
                color: _done ? const Color(0xFF2E7D32) : const Color(0xFFEF6C00)),
            title: Text(tr(_done ? 'work_finished' : 'in_workshop_now')),
            subtitle: Text(tr(_done ? 'work_finished_hint' : 'in_workshop_hint')),
            value: _done,
            onChanged: (v) => setState(() => _done = v),
          ),
        ),
        if (_done && _servicing) ...[
          gap,
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('set_next_service')),
                  value: _setNext,
                  onChanged: (v) => setState(() => _setNext = v),
                ),
                if (_setNext)
                  Row(children: [
                    Expanded(child: NumField(controller: _nextKm, label: '${tr('at_km')} (${tr('km')})')),
                    gap,
                    Expanded(child: DateButton(label: tr('date'), value: _nextDate, onChanged: (d) => setState(() => _nextDate = d))),
                  ]),
              ]),
            ),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check_rounded), label: Text(tr('save'))),
      ]),
    );
  }
}

/// Every service and repair of the fleet: cars in the workshop first.
class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  Period _p = Period.month();
  List<Maintenance>? _items;
  List<Maintenance> _open = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final open = await Db.maintenance(openOnly: true);
    final items = await Db.maintenance(from: _p.from, to: _p.to);
    if (mounted) {
      setState(() {
        _open = open;
        _items = items.where((m) => m.done).toList();
      });
    }
  }

  Future<void> _add() async {
    final v = await pickVehicle(context);
    if (v == null || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => MaintenanceForm(vehicle: v)));
    _load();
  }

  Future<void> _edit(Maintenance m) async {
    final v = await Db.vehicle(m.vehicleId);
    if (v == null || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => MaintenanceForm(vehicle: v, record: m)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final total = (items ?? []).fold(0.0, (a, m) => a + m.cost);
    return Scaffold(
      appBar: BlueBar(title: Text(tr('maintenance'))),
      floatingActionButton: FloatingActionButton(onPressed: _add, tooltip: tr('add_maintenance'), child: const Icon(Icons.add_rounded)),
      body: ListView(padding: const EdgeInsets.fromLTRB(8, 8, 8, 88), children: [
        if (_open.isNotEmpty) ...[
          SectionTitle(tr('in_workshop_now')),
          for (final m in _open) MaintenanceTile(m, showPlate: true, onTap: () => _edit(m)),
        ],
        PeriodBar(value: _p, onChanged: (p) {
          setState(() => _p = p);
          _load();
        }),
        if (items != null && items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: KV(tr('maintenance_cost'), app.money(total), bold: true),
          ),
        if (items == null)
          const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
        else if (items.isEmpty)
          Empty(icon: Icons.build_circle_rounded, message: tr('no_maintenance'))
        else
          for (final m in items) MaintenanceTile(m, showPlate: true, onTap: () => _edit(m)),
      ]),
    );
  }
}

/// A fine in a list.
class FineTile extends StatelessWidget {
  const FineTile(this.f, {super.key, this.onTap});
  final Fine f;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = fineColors[f.status] ?? Colors.grey;
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(backgroundColor: c.withValues(alpha: 0.12), child: Icon(Icons.local_police_rounded, color: c, size: 20)),
        title: Text([if (f.plate != null) f.plate!, if ((f.description ?? '').isNotEmpty) f.description!].join('  ·  ')),
        subtitle: Text([
          app.dateTime(f.date),
          if (f.partyName != null) f.partyName!,
          if (f.contractId != null) '${tr('contract')} #${ticketOf(f.contractId)}',
          tr('fs_${f.status}'),
        ].join('  ·  '), maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Text(app.money(f.amount), style: TextStyle(fontWeight: FontWeight.bold, color: c)),
      ),
    );
  }
}

/// Records a traffic fine, toll or parking ticket on a car. The renter is
/// found from the contract the car was on at that time; the fine can then
/// be put on their account.
class FineForm extends StatefulWidget {
  const FineForm({super.key, this.vehicle, this.fine});
  final Vehicle? vehicle;
  final Fine? fine;

  @override
  State<FineForm> createState() => _FineFormState();
}

class _FineFormState extends State<FineForm> {
  late final Fine f = widget.fine ?? Fine(date: DateTime.now(), vehicleId: widget.vehicle?.id, plate: widget.vehicle?.plate);
  late final _number = TextEditingController(text: f.number ?? '');
  late final _desc = TextEditingController(text: f.description ?? '');
  late final _place = TextEditingController(text: f.place ?? '');
  late final _amount = TextEditingController(text: numText(f.amount));
  late final _note = TextEditingController(text: f.note ?? '');
  late DateTime _date = f.date;
  late String? _plate = f.plate;
  late int? _vehicleId = f.vehicleId;
  Contract? _match;

  @override
  void initState() {
    super.initState();
    _findMatch();
  }

  Future<void> _findMatch() async {
    if (_vehicleId == null) return;
    final c = f.contractId != null ? await Db.contract(f.contractId) : await Db.contractAt(_vehicleId!, _date);
    if (mounted) setState(() => _match = c);
  }

  Future<void> _save({bool charge = false}) async {
    if (_vehicleId == null) {
      toast(context, tr('vehicle_required'));
      return;
    }
    final amount = (parseNum(_amount.text) ?? 0).toDouble();
    if (amount <= 0) {
      toast(context, tr('amount_required'));
      return;
    }
    f
      ..date = _date
      ..vehicleId = _vehicleId
      ..number = _number.text.trim()
      ..description = _desc.text.trim()
      ..place = _place.text.trim()
      ..amount = amount
      ..note = _note.text.trim();
    if (widget.fine == null || f.status == 'open') {
      f.contractId = _match?.id;
      f.partyId = _match?.partyId;
    }
    await Db.saveFine(f);
    if (charge) {
      final ok = await Db.chargeFine(f.id!);
      if (mounted) toast(context, tr(ok ? 'fine_charged' : 'fine_no_renter'));
    }
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _setStatus(String s) async {
    await Db.setFineStatus(f.id!, s);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12, width: 12);
    final cs = Theme.of(context).colorScheme;
    final locked = f.status == 'charged';
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr(widget.fine == null ? 'add_fine' : 'fine')),
        actions: [
          if (f.id != null && !locked)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                if (!await confirm(context, tr('confirm_delete'))) return;
                await Db.deleteFine(f.id!);
                if (context.mounted) Navigator.pop(context, true);
              },
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: _plate == null ? const Icon(Icons.directions_car_filled_rounded) : PlateChip(_plate!),
            title: Text(_plate == null ? tr('choose_vehicle') : tr('vehicle')),
            trailing: locked ? null : const Icon(Icons.chevron_right_rounded),
            onTap: locked
                ? null
                : () async {
                    final v = await pickVehicle(context, from: _date, to: _date);
                    if (v == null) return;
                    setState(() {
                      _vehicleId = v.id;
                      _plate = v.plate;
                    });
                    _findMatch();
                  },
          ),
        ),
        gap,
        DateButton(
          label: tr('fine_date'),
          value: _date,
          time: true,
          onChanged: locked
              ? (_) {}
              : (d) {
                  setState(() => _date = d ?? _date);
                  _findMatch();
                },
        ),
        gap,
        Card(
          margin: EdgeInsets.zero,
          color: _match == null ? cs.errorContainer.withValues(alpha: 0.4) : Colors.green.withValues(alpha: 0.08),
          child: ListTile(
            leading: Icon(_match == null ? Icons.help_outline_rounded : Icons.person_search_rounded),
            title: Text(_match == null ? tr('fine_no_contract') : '${_match!.partyName ?? ''}  ·  #${_match!.ticket}'),
            subtitle: _match == null
                ? Text(tr('fine_company_hint'))
                : Text('${app.dateTime(_match!.outAt)} → ${app.dateTime(_match!.returnedAt ?? _match!.dueAt)}'),
            onTap: _match == null
                ? null
                : () => Navigator.push(context, MaterialPageRoute(builder: (_) => ContractScreen(id: _match!.id!))),
          ),
        ),
        gap,
        Row(children: [
          Expanded(child: TextField(controller: _number, decoration: InputDecoration(labelText: tr('violation_no')))),
          gap,
          Expanded(child: NumField(controller: _amount, label: tr('amount'))),
        ]),
        gap,
        TextField(controller: _desc, decoration: InputDecoration(labelText: tr('violation'), hintText: tr('violation_hint'))),
        gap,
        TextField(controller: _place, decoration: InputDecoration(labelText: tr('place'))),
        gap,
        TextField(controller: _note, decoration: InputDecoration(labelText: tr('note'))),
        if (f.id != null) ...[
          gap,
          Center(child: Chip(label: Text(tr('fs_${f.status}')))),
        ],
        const SizedBox(height: 24),
        if (!locked)
          FilledButton.icon(onPressed: () => _save(), icon: const Icon(Icons.check_rounded), label: Text(tr('save'))),
        if (!locked && _match != null) ...[
          gap,
          FilledButton.tonalIcon(
            onPressed: () => _save(charge: true),
            icon: const Icon(Icons.person_add_alt_rounded),
            label: Text(tr('charge_renter')),
          ),
        ],
        if (f.id != null && f.status == 'open') ...[
          gap,
          Row(children: [
            Expanded(
              child: OutlinedButton(onPressed: () => _setStatus('paid'), child: Text(tr('fine_paid_company'))),
            ),
            gap,
            Expanded(child: OutlinedButton(onPressed: () => _setStatus('waived'), child: Text(tr('fs_waived')))),
          ]),
        ],
      ]),
    );
  }
}

/// Traffic fines and tolls: open ones first, matched to renters.
class FinesScreen extends StatefulWidget {
  const FinesScreen({super.key});

  @override
  State<FinesScreen> createState() => _FinesScreenState();
}

class _FinesScreenState extends State<FinesScreen> {
  String? _status = 'open';
  List<Fine>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.fines(status: _status);
    if (mounted) setState(() => _items = items);
  }

  Future<void> _open(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final total = (items ?? []).fold(0.0, (a, f) => a + f.amount);
    return Scaffold(
      appBar: BlueBar(title: Text(tr('fines'))),
      floatingActionButton:
          FloatingActionButton(onPressed: () => _open(const FineForm()), tooltip: tr('add_fine'), child: const Icon(Icons.add_rounded)),
      body: Column(children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            for (final s in [null, ...Fine.statuses])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: ChoiceChip(
                  label: Text(s == null ? tr('all') : tr('fs_$s')),
                  selected: _status == s,
                  onSelected: (_) {
                    setState(() => _status = s);
                    _load();
                  },
                ),
              ),
          ]),
        ),
        if (items != null && items.isNotEmpty)
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: KV(tr('total'), app.money(total), bold: true)),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Empty(icon: Icons.local_police_rounded, message: tr('no_fines'))
                  : ListView(padding: const EdgeInsets.fromLTRB(8, 4, 8, 88), children: [
                      for (final f in items) FineTile(f, onTap: () => _open(FineForm(fine: f))),
                    ]),
        ),
      ]),
    );
  }
}

/// Seasons with higher prices: each rental day inside one costs its
/// percent more, shown as its own line on the invoice.
class SeasonsScreen extends StatefulWidget {
  const SeasonsScreen({super.key});

  @override
  State<SeasonsScreen> createState() => _SeasonsScreenState();
}

class _SeasonsScreenState extends State<SeasonsScreen> {
  List<Season> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await Db.seasons();
    if (mounted) setState(() => _items = s);
  }

  Future<void> _edit([Season? s]) async {
    final season = s ?? Season(name: '', from: DateTime.now(), to: DateTime.now().add(const Duration(days: 7)), pct: 10);
    final name = TextEditingController(text: season.name);
    final pct = TextEditingController(text: numText(season.pct));
    var from = season.from, to = season.to;
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(tr(s == null ? 'add_season' : 'season')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, autofocus: s == null, decoration: InputDecoration(labelText: tr('name'), hintText: tr('season_hint'))),
            const SizedBox(height: 12),
            DateButton(label: tr('from'), value: from, onChanged: (d) => setD(() => from = d ?? from)),
            const SizedBox(height: 12),
            DateButton(label: tr('to'), value: to, onChanged: (d) => setD(() => to = d ?? to)),
            const SizedBox(height: 12),
            NumField(controller: pct, label: tr('season_pct')),
          ]),
          actions: [
            if (s != null) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: Text(tr('delete'))),
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: Text(tr('save'))),
          ],
        ),
      ),
    );
    if (res == 'delete' && s?.id != null) {
      await Db.deleteSeason(s!.id!);
    } else if (res == 'ok' && name.text.trim().isNotEmpty) {
      season
        ..name = name.text.trim()
        ..from = from.isAfter(to) ? to : from
        ..to = from.isAfter(to) ? from : to
        ..pct = (parseNum(pct.text) ?? 0).clamp(0, 300).toDouble();
      await Db.saveSeason(season);
    }
    _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: BlueBar(title: Text(tr('seasons'))),
        floatingActionButton: FloatingActionButton(onPressed: _edit, child: const Icon(Icons.add_rounded)),
        body: _items.isEmpty
            ? Empty(icon: Icons.wb_sunny_rounded, message: tr('no_seasons'))
            : ListView(padding: const EdgeInsets.all(8), children: [
                Padding(padding: const EdgeInsets.all(8), child: Text(tr('seasons_hint'))),
                for (final s in _items)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.wb_sunny_rounded, color: Color(0xFFEF6C00)),
                      title: Text(s.name),
                      subtitle: Text('${app.date(s.from)} → ${app.date(s.to)}'),
                      trailing: Text('+${app.number(s.pct)}%', style: const TextStyle(fontWeight: FontWeight.bold)),
                      onTap: () => _edit(s),
                    ),
                  ),
              ]),
      );
}
