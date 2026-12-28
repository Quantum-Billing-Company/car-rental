import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../widgets.dart';
import 'contract_form.dart';
import 'contracts.dart';
import 'vehicles.dart';

/// The availability calendar: one row per car, one column per day. Each
/// day shows whether the car is reserved, out on rent (or overdue), was
/// rented, or is in the workshop. Tapping a free day starts a contract for
/// that car and day; tapping a booked day opens its contract.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  static const _cell = 44.0;
  static const _rowH = 46.0;
  late DateTime _start = _today().subtract(const Duration(days: 2));
  int _days = 21;
  List<Vehicle> _cars = [];
  List<Contract> _contracts = [];
  List<Maintenance> _work = [];
  String? _category;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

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
    final end = _start.add(Duration(days: _days));
    final cars = await Db.vehicles();
    final contracts = await Db.contractsBetween(_start, end);
    final work = await Db.maintenance(openOnly: true);
    if (mounted) {
      setState(() {
        _cars = cars.where((v) => v.status != 'out').toList();
        _contracts = contracts;
        _work = work;
      });
    }
  }

  /// The contract holding [v] on [day], if any.
  Contract? _on(Vehicle v, DateTime day) {
    final from = day, to = day.add(const Duration(days: 1));
    final now = DateTime.now();
    for (final c in _contracts) {
      if (c.vehicleId != v.id) continue;
      final end = c.closed ? (c.returnedAt ?? c.dueAt) : (c.open && c.dueAt.isBefore(now) ? now : c.dueAt);
      if (c.outAt.isBefore(to) && end.isAfter(from)) return c;
    }
    return null;
  }

  bool _inWorkshop(Vehicle v, DateTime day) =>
      _work.any((m) => m.vehicleId == v.id && !m.date.isAfter(day.add(const Duration(days: 1)))) &&
      !day.isBefore(_today()) &&
      day.difference(_today()).inDays < 3;

  Color _color(Contract c) {
    if (c.isOverdue()) return statusColors['overdue']!;
    return switch (c.status) {
      'reserved' => statusColors['reserved']!,
      'open' => statusColors['open']!,
      _ => statusColors['closed']!.withValues(alpha: 0.45),
    };
  }

  Future<void> _tap(Vehicle v, DateTime day, Contract? c) async {
    if (c != null) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => ContractScreen(id: c.id!)));
    } else {
      if (day.isBefore(_today())) return;
      final now = DateTime.now();
      final from = day == _today() ? DateTime(now.year, now.month, now.day, now.hour, now.minute) : day.add(const Duration(hours: 9));
      await Navigator.push(context, MaterialPageRoute(builder: (_) => ContractForm(vehicle: v, from: from)));
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final days = [for (var i = 0; i < _days; i++) _start.add(Duration(days: i))];
    final cars = _category == null ? _cars : _cars.where((v) => v.category == _category).toList();
    final today = _today();
    final dayFmt = DateFormat('E', app.lang);
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr('availability')),
        actions: [
          IconButton(
            tooltip: tr('previous'),
            icon: Icon(app.rtl ? Icons.chevron_right_rounded : Icons.chevron_left_rounded),
            onPressed: () {
              setState(() => _start = _start.subtract(const Duration(days: 7)));
              _load();
            },
          ),
          TextButton(
            onPressed: () {
              setState(() => _start = today.subtract(const Duration(days: 2)));
              _load();
            },
            child: Text(tr('today'), style: const TextStyle(color: Colors.white)),
          ),
          IconButton(
            tooltip: tr('next'),
            icon: Icon(app.rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded),
            onPressed: () {
              setState(() => _start = _start.add(const Duration(days: 7)));
              _load();
            },
          ),
        ],
      ),
      body: Column(children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(children: [
            for (final c in [null, ...Vehicle.categories])
              if (c == null || _cars.any((v) => v.category == c))
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    label: Text(c == null ? tr('all') : tr('cat_$c')),
                    selected: _category == c,
                    onSelected: (_) => setState(() => _category = c),
                  ),
                ),
            const SizedBox(width: 8),
            for (final n in [14, 21, 31])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: ChoiceChip(
                  label: Text('$n ${tr('days')}'),
                  selected: _days == n,
                  onSelected: (_) {
                    setState(() => _days = n);
                    _load();
                  },
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Wrap(spacing: 12, runSpacing: 4, children: [
            for (final (k, col) in [
              ('cs_reserved', statusColors['reserved']!),
              ('cs_open', statusColors['open']!),
              ('cs_overdue', statusColors['overdue']!),
              ('cs_closed', statusColors['closed']!.withValues(alpha: 0.45)),
              ('vs_maintenance', carStateColors['maintenance']!),
            ])
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 12, height: 12, decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 4),
                Text(tr(k), style: const TextStyle(fontSize: 12)),
              ]),
          ]),
        ),
        Expanded(
          child: cars.isEmpty
              ? Empty(icon: Icons.directions_car_filled_rounded, message: tr('no_vehicles'))
              : SingleChildScrollView(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    // The cars, fixed on the side.
                    Column(children: [
                      const SizedBox(height: 48),
                      for (final v in cars)
                        InkWell(
                          onTap: () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => VehicleScreen(id: v.id!)));
                            _load();
                          },
                          child: Container(
                            width: 118,
                            height: _rowH,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            alignment: AlignmentDirectional.centerStart,
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                              FittedBox(child: PlateChip(v.plate)),
                              Text('${v.make ?? ''} ${v.model ?? ''}',
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: cs.outline)),
                            ]),
                          ),
                        ),
                    ]),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            for (final d in days)
                              Container(
                                width: _cell,
                                height: 48,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: d == today ? cs.primary.withValues(alpha: 0.12) : null,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                  Text(dayFmt.format(d), style: TextStyle(fontSize: 10, color: cs.outline)),
                                  Text('${d.day}',
                                      style: TextStyle(fontWeight: FontWeight.bold, color: d == today ? cs.primary : null)),
                                ]),
                              ),
                          ]),
                          for (final v in cars)
                            SizedBox(
                              height: _rowH,
                              child: Row(children: [
                                for (final d in days)
                                  Builder(builder: (context) {
                                    final c = _on(v, d);
                                    final work = c == null && _inWorkshop(v, d);
                                    final first = c != null && (_on(v, d.subtract(const Duration(days: 1)))?.id != c.id);
                                    final last = c != null && (_on(v, d.add(const Duration(days: 1)))?.id != c.id);
                                    final r = Radius.circular(10);
                                    return InkWell(
                                      onTap: work ? null : () => _tap(v, d, c),
                                      child: Container(
                                        width: _cell,
                                        height: _rowH,
                                        padding: EdgeInsets.only(top: 6, bottom: 6, left: first ? 3 : 0, right: last ? 3 : 0),
                                        decoration: BoxDecoration(
                                          border: Border(
                                            left: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.4), width: 0.5),
                                            bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.4), width: 0.5),
                                          ),
                                          color: d == today ? cs.primary.withValues(alpha: 0.05) : null,
                                        ),
                                        child: c == null && !work
                                            ? null
                                            : Container(
                                                alignment: Alignment.center,
                                                decoration: BoxDecoration(
                                                  color: work ? carStateColors['maintenance'] : _color(c!),
                                                  borderRadius: BorderRadiusDirectional.horizontal(
                                                    start: first || work ? r : Radius.zero,
                                                    end: last || work ? r : Radius.zero,
                                                  ),
                                                ),
                                                child: first
                                                    ? Text(
                                                        (c.partyName ?? '').split(' ').first,
                                                        maxLines: 1,
                                                        overflow: TextOverflow.clip,
                                                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                                      )
                                                    : (work ? const Icon(Icons.build_rounded, size: 14, color: Colors.white) : null),
                                              ),
                                      ),
                                    );
                                  }),
                              ]),
                            ),
                        ]),
                      ),
                    ),
                  ]),
                ),
        ),
      ]),
    );
  }
}
