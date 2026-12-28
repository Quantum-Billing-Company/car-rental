import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../rental.dart';
import '../widgets.dart';
import 'clients.dart';
import 'contracts.dart';
import 'damage.dart';
import 'photos.dart';
import 'products.dart';
import 'staff.dart';
import 'vehicles.dart';

/// Quick rental lengths offered as chips, in days.
const quickDays = [1, 2, 3, 7, 14, 30];

/// Makes a rental contract or a reservation: the renter and their papers,
/// the car, the dates, the prices (copied from the car, which can be
/// changed for this contract), the extras, the deposit and any advance.
/// When the car goes out now (or a reservation is started, [start]), it
/// also records the odometer, the fuel, the car's condition and photos.
/// Also edits a live contract, e.g. to extend it or add an extra.
class ContractForm extends StatefulWidget {
  const ContractForm({super.key, this.customer, this.vehicle, this.contract, this.start = false, this.from});
  final Party? customer;
  final Vehicle? vehicle;

  /// A live contract to edit, or a reservation to start.
  final Contract? contract;
  final bool start;

  /// When the rental starts (e.g. a day tapped on the calendar).
  final DateTime? from;

  @override
  State<ContractForm> createState() => _ContractFormState();
}

class _ContractFormState extends State<ContractForm> {
  late final Contract c = widget.contract ?? _fresh();
  late final _day = TextEditingController(text: numText(c.rateDay));
  late final _week = TextEditingController(text: numText(c.rateWeek));
  late final _month = TextEditingController(text: numText(c.rateMonth));
  late final _kmDay = TextEditingController(text: numText(c.kmDay));
  late final _extraKm = TextEditingController(text: numText(c.extraKm));
  late final _discount = TextEditingController(text: numText(c.discountPct));
  late final _deposit = TextEditingController(text: numText(c.deposit));
  late final _advance = TextEditingController();
  late final _km = TextEditingController(text: numText(c.kmOut));
  late final _driver2 = TextEditingController(text: c.driver2 ?? '');
  late final _driver2Licence = TextEditingController(text: c.driver2Licence ?? '');
  late final _notes = TextEditingController(text: c.notesOut ?? '');
  late final _note = TextEditingController(text: c.note ?? '');
  late DateTime _out = c.outAt;
  late DateTime _due = c.dueAt;
  late int _fuel = c.fuelOut;
  late Map<String, String> _damage = {...c.damageOut};
  late final List<String> _photos = [...c.photosOut];
  late final List<ContractItem> _items = [for (final i in c.items) i.copy()];
  late String _depositMethod = c.depositMethod;
  String _advanceMethod = 'cash';
  late String? _branchOut = c.branchOut;
  late String? _branchIn = c.branchIn;
  Party? _customer;
  Vehicle? _vehicle;
  Staff? _staff;
  List<Season> _seasons = [];
  late bool _goesOut = widget.contract == null ? (widget.from == null || !widget.from!.isAfter(DateTime.now().add(const Duration(hours: 2)))) : (c.open || widget.start);
  bool _saving = false;

  bool get _editing => c.id != null && !widget.start;

  /// The car's condition is taken when it goes out: now, or when a
  /// reservation starts.
  bool get _checkout => _goesOut && (c.id == null || widget.start || c.open);

  Contract _fresh() {
    final now = DateTime.now();
    final start = widget.from ?? DateTime(now.year, now.month, now.day, now.hour, now.minute);
    final branch = app.branches.isEmpty ? null : app.branches.first;
    return Contract(
      date: now,
      outAt: start,
      dueAt: start.add(Duration(days: app.defaultDays)),
      branchOut: branch,
      branchIn: branch,
    );
  }

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final cust = widget.customer ?? await Db.party(c.partyId ?? -1);
    final v = widget.vehicle ?? await Db.vehicle(c.vehicleId);
    final st = c.staffId != null ? await Db.staffMember(c.staffId) : await defaultStaff();
    final seasons = await Db.seasons();
    if (!mounted) return;
    setState(() {
      _customer = cust;
      _staff = st;
      _seasons = seasons;
      if (c.id == null && cust != null && cust.discountPct > 0) _discount.text = numText(cust.discountPct);
    });
    if (v != null) _setVehicle(v, prices: c.id == null);
    if (widget.start && v != null && (parseNum(_km.text) ?? 0) < v.mileage) _km.text = numText(v.mileage);
  }

  /// A new car: its prices, allowance, deposit and odometer.
  void _setVehicle(Vehicle v, {bool prices = true}) {
    setState(() {
      _vehicle = v;
      if (prices) {
        _day.text = numText(v.rateDay);
        _week.text = numText(v.rateWeek);
        _month.text = numText(v.rateMonth);
        _kmDay.text = numText(v.kmDay);
        _extraKm.text = numText(v.extraKm);
        _deposit.text = numText(v.deposit);
      }
      if ((parseNum(_km.text) ?? 0) < v.mileage) _km.text = numText(v.mileage);
      if (c.id == null && (v.branch ?? '').isNotEmpty) _branchOut = v.branch;
    });
  }

  Future<void> _pickCustomer() async {
    final p = await pickClient(context);
    if (p == null || p.id == null) return;
    setState(() {
      _customer = p;
      if (p.discountPct > 0) _discount.text = numText(p.discountPct);
    });
  }

  Future<void> _pickVehicle() async {
    final v = await pickVehicle(context, from: _out, to: _due, exceptContract: c.id);
    if (v != null) _setVehicle(v);
  }

  Future<void> _addExtra() async {
    final p = await pickProduct(context, rental: true);
    if (p == null) return;
    setState(() {
      final same = _items.where((i) => i.productId != null && i.productId == p.id).firstOrNull;
      if (same != null) {
        same.qty += 1;
      } else {
        _items.add(ContractItem(productId: p.id, name: p.name, kind: p.kind == 'part' ? 'once' : p.kind, price: p.price, cost: p.cost));
      }
    });
  }

  Future<void> _editExtra(ContractItem it) async {
    final qty = TextEditingController(text: app.number(it.qty));
    final price = TextEditingController(text: numText(it.price));
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(it.name),
        content: Row(children: [
          Expanded(child: NumField(controller: qty, label: tr('qty'))),
          const SizedBox(width: 8),
          Expanded(child: NumField(controller: price, label: it.daily ? tr('price_per_day') : tr('price'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: Text(tr('delete'))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: Text(tr('ok'))),
        ],
      ),
    );
    if (res == null) return;
    setState(() {
      if (res == 'delete') {
        _items.remove(it);
      } else {
        it.qty = (parseNum(qty.text) ?? 1).clamp(0.01, 1e6).toDouble();
        it.price = (parseNum(price.text) ?? 0).clamp(0, 1e9).toDouble();
      }
    });
  }

  void _setDays(int days) => setState(() => _due = _out.add(Duration(days: days)));

  Contract _draft() {
    double m(TextEditingController x) => (parseNum(x.text) ?? 0).toDouble();
    return Contract(
      id: c.id,
      date: c.date,
      outAt: _out,
      dueAt: _due,
      rateDay: m(_day),
      rateWeek: m(_week),
      rateMonth: m(_month),
      kmDay: m(_kmDay).round(),
      extraKm: m(_extraKm),
      kmOut: m(_km).round(),
      fuelOut: _fuel,
      items: _items,
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    final cust = _customer;
    final v = _vehicle;
    if (cust?.id == null) {
      toast(context, tr('customer_required'));
      return;
    }
    if (v?.id == null) {
      toast(context, tr('vehicle_required'));
      return;
    }
    if (!_due.isAfter(_out)) {
      toast(context, tr('due_after_out'));
      return;
    }
    // The car must be free for these dates, and in service if it goes out now.
    final clash = await Db.clashFor(v!.id!, _out, _due, except: c.id);
    if (!mounted) return;
    if (clash != null) {
      toast(context, tr('car_booked').replaceAll('{contract}', clash.ticket).replaceAll('{from}', app.date(clash.outAt)).replaceAll('{to}', app.date(clash.dueAt)));
      return;
    }
    final fresh = await Db.vehicle(v.id);
    if (!mounted) return;
    if (_checkout && fresh != null && fresh.status != 'available') {
      toast(context, tr('car_not_available').replaceAll('{state}', tr('vs_${fresh.status}')));
      return;
    }
    // The renter: blocked stops here; other problems ask first.
    final problems = renterProblems(cust!, _due);
    if (problems.contains('renter_blocked')) {
      toast(context, tr('renter_blocked'));
      return;
    }
    if (problems.isNotEmpty && !_editing) {
      final go = await confirm(context, '${problems.map(tr).join('\n')}\n\n${tr('continue_anyway')}');
      if (!go || !mounted) return;
    }
    final km = (parseNum(_km.text) ?? 0).round();
    if (_checkout && fresh != null && km > 0 && km < fresh.mileage) {
      final ok = await confirm(context, tr('mileage_lower').replaceAll('{km}', app.number(fresh.mileage)));
      if (!ok || !mounted) return;
    }
    setState(() => _saving = true);
    final d = _draft();
    c
      ..partyId = cust.id
      ..partyName = cust.name
      ..partyPhone = cust.phone
      ..vehicleId = v.id
      ..plate = v.plate
      ..vehicleTitle = v.title
      ..outAt = _out
      ..dueAt = _due
      ..rateDay = d.rateDay
      ..rateWeek = d.rateWeek
      ..rateMonth = d.rateMonth
      ..kmDay = d.kmDay
      ..extraKm = d.extraKm
      ..discountPct = (parseNum(_discount.text) ?? 0).clamp(0, 100).toDouble()
      ..deposit = (parseNum(_deposit.text) ?? 0).toDouble()
      ..depositMethod = _depositMethod
      ..driver2 = _driver2.text.trim()
      ..driver2Licence = _driver2Licence.text.trim()
      ..branchOut = _branchOut
      ..branchIn = _branchIn
      ..staffId = _staff?.id
      ..staffName = _staff?.name
      ..note = _note.text.trim()
      ..items = _items;
    if (_checkout) {
      c
        ..status = 'open'
        ..kmOut = km
        ..fuelOut = _fuel
        ..damageOut = _damage
        ..notesOut = _notes.text.trim()
        ..photosOut = _photos;
      if (widget.start) c.outAt = _out;
    } else if (c.id == null) {
      c.status = 'reserved';
    }
    try {
      await Db.saveContract(c);
      final advance = (parseNum(_advance.text) ?? 0).toDouble();
      if (advance > 0) await Db.addPayment(cust.id!, advance, '${tr('advance')} #${c.ticket}', method: _advanceMethod);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        toast(context, '$e');
      }
      return;
    }
    if (!mounted) return;
    if (_editing) {
      Navigator.pop(context, true);
      return;
    }
    await Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => ContractScreen(id: c.id!, justOpened: true)), result: true);
  }

  Widget _head(String text, IconData icon) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Row(children: [
          Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Text(text, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
        ]),
      );

  Widget _renter() {
    final cs = Theme.of(context).colorScheme;
    final p = _customer;
    final problems = p == null ? <String>[] : renterProblems(p, _due);
    return Card(
      color: p == null ? cs.secondaryContainer : (problems.isEmpty ? null : cs.errorContainer.withValues(alpha: 0.35)),
      child: Column(children: [
        ListTile(
          leading: CircleAvatar(child: Icon(p?.blocked == true ? Icons.block_rounded : Icons.person_rounded)),
          title: Text(p?.name ?? tr('choose_renter')),
          subtitle: Text(p == null ? tr('choose_renter_hint') : renterLine(p)),
          trailing: _editing ? null : const Icon(Icons.chevron_right_rounded),
          onTap: _editing ? null : _pickCustomer,
        ),
        if (p != null && problems.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(children: [
              Icon(Icons.warning_amber_rounded, color: cs.error, size: 18),
              const SizedBox(width: 6),
              Expanded(child: Text(problems.map(tr).join('  ·  '), style: TextStyle(color: cs.error, fontSize: 12))),
              TextButton(
                onPressed: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => ClientForm(client: p)));
                  final again = await Db.party(p.id!);
                  if (mounted) setState(() => _customer = again);
                },
                child: Text(tr('edit')),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _estimate() {
    final cs = Theme.of(context).colorScheme;
    final d = _draft();
    final (days, hours, lines) = contractCharges(d, seasons: _seasons, tank: _vehicle?.tank ?? 50);
    final gross = chargesTotal(lines);
    final pct = (parseNum(_discount.text) ?? 0).clamp(0, 100);
    final net = r2(gross - gross * pct / 100);
    final (tax, total) = app.applyTax(net);
    return Card(
      color: cs.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Row(children: [
            Icon(Icons.calculate_rounded, color: cs.onPrimaryContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${tr('estimate')}: $days ${tr('days')}${hours > 0 ? ' + $hours ${tr('hours')}' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 6),
          for (final l in lines) KV('${l.name}  (${app.number(l.qty)} × ${app.money(l.price)})', app.money(l.total)),
          if (pct > 0) KV('${tr('discount')} ${app.number(pct)}%', '- ${app.money(gross - net)}'),
          if (tax > 0) KV('${tr('tax')} ${app.number(app.taxRate)}%', app.money(tax)),
          const Divider(),
          KV(tr('total'), app.money(total), bold: true),
          if ((parseNum(_deposit.text) ?? 0) > 0) KV(tr('deposit'), app.money(parseNum(_deposit.text)!)),
          if (d.kmDay > 0)
            KV(tr('km_allowed'), '${app.number(d.kmDay * days)}\u00A0${tr('km')}  ·  ${app.money(d.extraKm)} / ${tr('km')}')
          else
            KV(tr('km_allowed'), tr('unlimited')),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const gap = SizedBox(height: 12, width: 12);
    final v = _vehicle;
    final days = rentalPeriod(_out, _due).$1;
    return Scaffold(
      appBar: BlueBar(
        title: Text(widget.start
            ? '${tr('start_rental')} #${c.ticket}'
            : _editing
                ? '${tr('contract')} #${c.ticket}'
                : tr(_goesOut ? 'new_contract' : 'new_reservation')),
        actions: [IconButton(onPressed: _saving ? null : _save, icon: const Icon(Icons.check_rounded))],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        if (c.id == null)
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: true, icon: const Icon(Icons.key_rounded), label: Text(tr('car_goes_out_now'))),
              ButtonSegment(value: false, icon: const Icon(Icons.event_available_rounded), label: Text(tr('reserve_for_later'))),
            ],
            selected: {_goesOut},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() {
              _goesOut = s.first;
              if (_goesOut && _out.isAfter(DateTime.now())) {
                final len = _due.difference(_out);
                _out = DateTime.now();
                _due = _out.add(len);
              }
            }),
          ),
        _head(tr('renter'), Icons.badge_rounded),
        _renter(),
        _head(tr('period'), Icons.date_range_rounded),
        Row(children: [
          Expanded(
            child: DateButton(
              label: tr('out_at'),
              value: _out,
              time: true,
              onChanged: (x) => setState(() {
                if (x == null) return;
                final len = _due.difference(_out);
                _out = x;
                _due = x.add(len);
              }),
            ),
          ),
          gap,
          Expanded(
            child: DateButton(
              label: tr('due_at'),
              value: _due,
              time: true,
              warn: !_due.isAfter(_out),
              onChanged: (x) => setState(() => _due = x ?? _due),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 4, children: [
          for (final n in quickDays)
            ChoiceChip(
              visualDensity: VisualDensity.compact,
              label: Text(n == 7 ? tr('one_week') : (n == 30 ? tr('one_month') : '$n ${tr(n == 1 ? 'day' : 'days')}')),
              selected: _due.difference(_out).inMinutes == n * 24 * 60,
              onSelected: (_) => _setDays(n),
            ),
        ]),
        if (app.branches.isNotEmpty) ...[
          gap,
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: app.branches.contains(_branchOut) ? _branchOut : null,
                decoration: InputDecoration(labelText: tr('branch_out')),
                items: [for (final b in app.branches) DropdownMenuItem(value: b, child: Text(b))],
                onChanged: (x) => setState(() => _branchOut = x),
              ),
            ),
            gap,
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: app.branches.contains(_branchIn) ? _branchIn : null,
                decoration: InputDecoration(labelText: tr('branch_in')),
                items: [for (final b in app.branches) DropdownMenuItem(value: b, child: Text(b))],
                onChanged: (x) => setState(() => _branchIn = x),
              ),
            ),
          ]),
        ],
        _head(tr('vehicle'), Icons.directions_car_filled_rounded),
        Card(
          color: v == null ? cs.secondaryContainer : null,
          child: ListTile(
            leading: v == null ? const CircleAvatar(child: Icon(Icons.directions_car_filled_rounded)) : PlateChip(v.plate),
            title: Text(v == null ? tr('choose_vehicle') : (v.title.isEmpty ? v.plate : v.title)),
            subtitle: Text(v == null
                ? tr('choose_vehicle_hint')
                : [tr('cat_${v.category}'), '${app.number(v.mileage)}\u00A0${tr('km')}'].join('  ·  ')),
            trailing: c.open && !widget.start ? null : const Icon(Icons.chevron_right_rounded),
            onTap: c.open && !widget.start ? null : _pickVehicle,
          ),
        ),
        _head(tr('prices'), Icons.sell_rounded),
        Row(children: [
          Expanded(child: NumField(controller: _day, label: tr('rate_day'), onChanged: (_) => setState(() {}))),
          gap,
          Expanded(child: NumField(controller: _week, label: tr('rate_week'), onChanged: (_) => setState(() {}))),
          gap,
          Expanded(child: NumField(controller: _month, label: tr('rate_month'), onChanged: (_) => setState(() {}))),
        ]),
        gap,
        Row(children: [
          Expanded(child: NumField(controller: _kmDay, label: tr('km_per_day'), onChanged: (_) => setState(() {}))),
          gap,
          Expanded(child: NumField(controller: _extraKm, label: tr('extra_km_price'), onChanged: (_) => setState(() {}))),
          gap,
          Expanded(child: NumField(controller: _discount, label: '${tr('discount')} %', onChanged: (_) => setState(() {}))),
        ]),
        _head(tr('extras'), Icons.add_box_rounded),
        Card(
          child: Column(children: [
            for (final it in _items)
              ListTile(
                dense: true,
                leading: Icon(it.daily ? Icons.today_rounded : Icons.receipt_rounded, color: cs.primary),
                title: Text(it.name),
                subtitle: Text(it.daily
                    ? '${app.number(it.qty)} × ${app.money(it.price)} / ${tr('day')} × $days'
                    : '${app.number(it.qty)} × ${app.money(it.price)}'),
                trailing: Text(app.money(it.totalFor(days)), style: const TextStyle(fontWeight: FontWeight.w600)),
                onTap: () => _editExtra(it),
              ),
            ListTile(
              leading: const Icon(Icons.add_rounded),
              title: Text(tr('add_extra')),
              subtitle: Text(tr('add_extra_hint')),
              onTap: _addExtra,
            ),
          ]),
        ),
        _head(tr('second_driver'), Icons.people_alt_rounded),
        Row(children: [
          Expanded(child: TextField(controller: _driver2, decoration: InputDecoration(labelText: tr('name')))),
          gap,
          Expanded(child: TextField(controller: _driver2Licence, decoration: InputDecoration(labelText: tr('licence_no')))),
        ]),
        _head(tr('payment'), Icons.account_balance_wallet_rounded),
        Row(children: [
          Expanded(child: NumField(controller: _deposit, label: tr('deposit'), onChanged: (_) => setState(() {}))),
          gap,
          DropdownButton<String>(
            value: _depositMethod,
            items: [for (final m in ['cash', 'card', 'transfer']) DropdownMenuItem(value: m, child: Text(tr(m)))],
            onChanged: (x) => setState(() => _depositMethod = x ?? _depositMethod),
          ),
        ]),
        if (!_editing) ...[
          gap,
          Row(children: [
            Expanded(child: NumField(controller: _advance, label: tr('advance_paid'))),
            gap,
            DropdownButton<String>(
              value: _advanceMethod,
              items: [for (final m in ['cash', 'card', 'transfer']) DropdownMenuItem(value: m, child: Text(tr(m)))],
              onChanged: (x) => setState(() => _advanceMethod = x ?? _advanceMethod),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(tr('advance_hint'), style: TextStyle(fontSize: 12, color: cs.outline)),
          ),
        ],
        gap,
        _estimate(),
        if (_checkout) ...[
          _head(tr('car_out'), Icons.key_rounded),
          NumField(controller: _km, label: '${tr('km_out')} (${tr('km')})'),
          gap,
          FuelSlider(value: _fuel, onChanged: (f) => setState(() => _fuel = f)),
          gap,
          ConditionCard(title: tr('condition_out'), values: _damage, onChanged: (m) => setState(() => _damage = m)),
          PhotoStrip(
            title: tr('photos_out'),
            paths: _photos,
            onAdd: () async {
              final p = await takeCarPhoto(context, 'out');
              if (p != null) setState(() => _photos.add(p));
            },
            onRemove: (p) => setState(() => _photos.remove(p)),
          ),
          TextField(
            controller: _notes,
            maxLines: 2,
            decoration: InputDecoration(labelText: tr('notes_out'), hintText: tr('notes_out_hint')),
          ),
        ],
        if (app.multiStaff) ...[
          gap,
          Card(
            child: ListTile(
              leading: const Icon(Icons.support_agent_rounded),
              title: Text(tr('agent')),
              subtitle: Text(_staff?.name ?? tr('no_staff')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final s = await pickStaff(context, agents: true);
                if (s != null) setState(() => _staff = s.id == null ? null : s);
              },
            ),
          ),
        ],
        gap,
        TextField(controller: _note, decoration: InputDecoration(labelText: tr('note'))),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          icon: Icon(_checkout ? Icons.key_rounded : Icons.check_circle_outline_rounded),
          label: Text(
              tr(_editing ? 'save' : (_checkout ? 'hand_over_car' : 'save_reservation')),
              style: const TextStyle(fontSize: 18)),
        ),
      ]),
    );
  }
}

/// The fuel gauge in eighths.
class FuelSlider extends StatelessWidget {
  const FuelSlider({super.key, required this.value, required this.onChanged, this.label});
  final int value;
  final ValueChanged<int> onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(children: [
            const Icon(Icons.local_gas_station_rounded),
            const SizedBox(width: 8),
            Flexible(child: Text(label ?? tr('fuel_level'), maxLines: 2, overflow: TextOverflow.ellipsis)),
            Expanded(
              flex: 2,
              child: Slider(
                value: value.toDouble(),
                min: 0,
                max: 8,
                divisions: 8,
                label: '$value/8',
                onChanged: (v) => onChanged(v.round()),
              ),
            ),
            Text('$value/8', style: const TextStyle(fontWeight: FontWeight.bold)),
          ]),
        ),
      );
}
