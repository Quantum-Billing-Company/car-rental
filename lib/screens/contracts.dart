import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../print_docs.dart';
import '../rental.dart';
import '../send.dart';
import '../widgets.dart';
import 'appointments.dart';
import 'clients.dart';
import 'contract_form.dart';
import 'damage.dart';
import 'fleet_ops.dart';
import 'invoice.dart';
import 'photos.dart';
import 'products.dart';
import 'scanner.dart';
import 'sell.dart';
import 'vehicles.dart';

/// Finds a contract by scanning its barcode, or typing its number or the
/// car's plate, and opens it.
Future<void> findContract(BuildContext context) async {
  final c = TextEditingController();
  final code = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('find_contract')),
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: InputDecoration(
          labelText: tr('contract_or_plate'),
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: hasCameraScan
              ? IconButton(
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  onPressed: () async {
                    final v = await scanBarcode(ctx);
                    if (v != null && ctx.mounted) Navigator.pop(ctx, v);
                  },
                )
              : null,
        ),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('ok'))),
      ],
    ),
  );
  if (code == null || code.trim().isEmpty || !context.mounted) return;
  final k = await Db.contractByCode(code);
  if (!context.mounted) return;
  if (k != null) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ContractScreen(id: k.id!)));
    return;
  }
  final v = await Db.vehicleByPlate(code);
  if (!context.mounted) return;
  if (v != null) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => VehicleScreen(id: v.id!)));
  } else {
    toast(context, tr('contract_not_found'));
  }
}

/// A contract in a list: the plate, the car and renter, the dates and the status.
class ContractTile extends StatelessWidget {
  const ContractTile(this.c, {super.key, this.onTap});
  final Contract c;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final late = c.isOverdue(now);
    final days = rentalPeriod(c.outAt, c.returnedAt ?? c.dueAt).$1;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(children: [
            Column(children: [
              PlateChip(c.plate ?? ''),
              const SizedBox(height: 6),
              Text('#${c.ticket}', style: TextStyle(fontWeight: FontWeight.bold, color: late ? cs.error : cs.outline)),
            ]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text([c.partyName ?? '', c.vehicleTitle ?? ''].where((x) => x.isNotEmpty).join('  ·  '),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  '${app.dateTime(c.outAt)} → ${app.dateTime(c.returnedAt ?? c.dueAt)}  ·  $days ${tr(days == 1 ? 'day' : 'days')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: late ? cs.error : cs.outline),
                ),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  StatusPill(c.status, late: late),
                  if (c.dueToday(now))
                    Text(tr('due_today'), style: const TextStyle(fontSize: 12, color: Color(0xFFEF6C00), fontWeight: FontWeight.w600)),
                  if (late) Text(overdueText(c, now), style: TextStyle(fontSize: 12, color: cs.error)),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// "3 h late" or "2 days late".
String overdueText(Contract c, [DateTime? now]) {
  final d = (now ?? DateTime.now()).difference(c.dueAt);
  return d.inHours < 24
      ? tr('hours_late').replaceAll('{n}', '${d.inHours < 1 ? 1 : d.inHours}')
      : tr('days_late').replaceAll('{n}', '${d.inDays}');
}

/// The contracts board: reservations, cars out on rent (overdue and due
/// today first), and returned ones.
class ContractsScreen extends StatefulWidget {
  const ContractsScreen({super.key, this.tab = 1, this.filter});
  final int tab;

  /// On the "on rent" tab: 'overdue' or 'today'.
  final String? filter;

  @override
  State<ContractsScreen> createState() => _ContractsScreenState();
}

class _ContractsScreenState extends State<ContractsScreen> with SingleTickerProviderStateMixin {
  static const _tabs = [
    ['reserved'],
    ['open'],
    ['closed', 'cancelled'],
  ];
  late final _tc = TabController(length: _tabs.length, vsync: this, initialIndex: widget.tab);
  final _q = TextEditingController();
  List<Contract>? _items;
  BoardCounts? _b;
  late String? _filter = widget.filter;

  @override
  void initState() {
    super.initState();
    _tc.addListener(() {
      if (!_tc.indexIsChanging) {
        _filter = null;
        _load();
      }
    });
    Db.contractsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Db.contractsChanged.removeListener(_load);
    _tc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    var items = await Db.contracts(statuses: _tabs[_tc.index], q: _q.text.trim(), limit: _tc.index == 2 ? 150 : 500);
    final now = DateTime.now();
    if (_tc.index == 1 && _filter == 'overdue') items = items.where((c) => c.isOverdue(now)).toList();
    if (_tc.index == 1 && _filter == 'today') items = items.where((c) => c.dueToday(now)).toList();
    final b = await Db.board();
    if (mounted) {
      setState(() {
        _items = items;
        _b = b;
      });
    }
  }

  Future<void> _open(Contract c) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ContractScreen(id: c.id!)));
    _load();
  }

  String _tabLabel(int i) {
    final b = _b;
    final n = b == null ? null : [null, b.rented, null][i];
    final label = tr(['reservations', 'on_rent', 'returned'][i]);
    return n == null ? label : '$label ($n)';
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final b = _b;
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr('contracts')),
        actions: [
          IconButton(
            tooltip: tr('find_contract'),
            icon: const Icon(Icons.qr_code_scanner_rounded),
            onPressed: () async {
              await findContract(context);
              _load();
            },
          ),
        ],
        bottom: TabBar(
          controller: _tc,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: [for (var i = 0; i < _tabs.length; i++) Tab(text: _tabLabel(i))],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: tr('new_contract'),
        onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const ContractForm()));
          _load();
        },
        child: const Icon(Icons.post_add_rounded),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _q,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_contract')),
            onChanged: (_) => _load(),
          ),
        ),
        if (_tc.index == 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(children: [
              for (final f in [null, 'today', 'overdue'])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    avatar: f == 'overdue' ? Icon(statusIcons['overdue'], size: 16, color: statusColors['overdue']) : null,
                    label: Text(switch (f) {
                      'today' => '${tr('due_today')} (${b?.dueToday ?? 0})',
                      'overdue' => '${tr('cs_overdue')} (${b?.overdue ?? 0})',
                      _ => tr('all'),
                    }),
                    selected: _filter == f,
                    onSelected: (_) {
                      setState(() => _filter = f);
                      _load();
                    },
                  ),
                ),
            ]),
          ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Empty(icon: Icons.assignment_rounded, message: tr('no_contracts'))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 88),
                        itemCount: items.length,
                        itemBuilder: (context, i) => ContractTile(items[i], onTap: () => _open(items[i])),
                      ),
                    ),
        ),
      ]),
    );
  }
}

/// One contract: the renter, the car, the dates, the kilometres and fuel,
/// the prices and extras, the deposit, the condition out and in, the photos
/// and the invoice, with what can be done next.
class ContractScreen extends StatefulWidget {
  const ContractScreen({super.key, required this.id, this.justOpened = false});
  final int id;
  final bool justOpened;

  @override
  State<ContractScreen> createState() => _ContractScreenState();
}

class _ContractScreenState extends State<ContractScreen> {
  Contract? _c;
  Party? _customer;
  Vehicle? _vehicle;
  Sale? _sale;
  List<Appointment> _trips = [];
  List<Fine> _fines = [];
  List<Season> _seasons = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await Db.contract(widget.id);
    final cust = c?.partyId == null ? null : await Db.party(c!.partyId!);
    final v = await Db.vehicle(c?.vehicleId);
    final s = c?.saleId == null ? null : await Db.sale(c!.saleId!);
    final trips = await Db.contractAppointments(widget.id);
    final fines = await Db.fines(contractId: widget.id);
    final seasons = await Db.seasons();
    if (mounted) {
      setState(() {
        _c = c;
        _customer = cust;
        _vehicle = v;
        _sale = s;
        _trips = trips;
        _fines = fines;
        _seasons = seasons;
      });
    }
  }

  Contract get c => _c!;

  Future<void> _go(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    _load();
  }

  Future<void> _guard(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (mounted) toast(context, '${tr('print_failed')}: $e');
    }
  }

  /// Moves the due date; the car must be free for the longer period.
  Future<void> _extend() async {
    final d = await pickDateTime(context, c.dueAt.add(const Duration(days: 1)), first: c.outAt);
    if (d == null || !mounted) return;
    if (!d.isAfter(c.outAt)) {
      toast(context, tr('due_after_out'));
      return;
    }
    final clash = await Db.clashFor(c.vehicleId!, c.outAt, d, except: c.id);
    if (!mounted) return;
    if (clash != null) {
      toast(context, tr('car_booked').replaceAll('{contract}', clash.ticket).replaceAll('{from}', app.date(clash.outAt)).replaceAll('{to}', app.date(clash.dueAt)));
      return;
    }
    final old = c.dueAt;
    await Db.setContract(c.id!, {
      'due_at': d.toIso8601String(),
      'note': [if ((c.note ?? '').isNotEmpty) c.note!, '${tr('extended')}: ${app.dateTime(old)} → ${app.dateTime(d)}'].join('\n'),
    });
    await _load();
    if (mounted) toast(context, tr('contract_extended').replaceAll('{date}', app.dateTime(d)));
  }

  Future<void> _cancel() async {
    if (!await confirm(context, tr(c.reserved ? 'cancel_reservation_confirm' : 'cancel_contract_confirm'))) return;
    final ok = await Db.cancelContract(c.id!);
    if (!mounted) return;
    if (!ok) {
      toast(context, tr('void_invoice_first'));
      return;
    }
    await _load();
  }

  /// Makes the invoice from what the contract costs on return, then settles
  /// the deposit. Returns true when the invoice was saved.
  Future<bool> _invoice() async {
    final (_, _, lines) = contractCharges(c, kmIn: c.kmIn, fuelIn: c.fuelIn, tank: _vehicle?.tank ?? 50, seasons: _seasons);
    if (lines.isEmpty) {
      toast(context, tr('nothing_to_invoice'));
      return false;
    }
    final staff = await Db.staffMember(c.staffId) ?? await defaultStaff();
    final cart = Cart()
      ..setCustomer(_customer)
      ..fromContract(c, lines, staff: staff);
    if (!mounted) return false;
    final done = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CheckoutScreen(cart: cart)));
    await _load();
    if ((done == true || _sale != null) && mounted) await _settleDeposit();
    return done == true || _sale != null;
  }

  /// The deposit held: pays what is still due on the invoice, and the rest
  /// goes back to the renter.
  Future<void> _settleDeposit() async {
    final held = c.depositHeld;
    if (held <= 0.004) return;
    final due = _sale?.due ?? 0;
    final use = due > 0.004 ? (held < due ? held : due) : 0.0;
    final back = r2(held - use);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('settle_deposit')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          KV(tr('deposit_held'), app.money(held)),
          if (use > 0) KV(tr('deposit_pays_invoice'), app.money(use)),
          KV(tr('deposit_back'), app.money(back), bold: true),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('later'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('settle'))),
        ],
      ),
    );
    if (ok != true) return;
    if (use > 0) await Db.payFromDeposit(c.id!, use);
    if (back > 0) await Db.returnDeposit(c.id!, back);
    await _load();
    if (mounted) toast(context, tr('deposit_settled'));
  }

  Future<void> _return() async {
    final done = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => ReturnScreen(contract: c, vehicle: _vehicle, seasons: _seasons)));
    await _load();
    if (done == true && mounted && c.closed && c.saleId == null) await _invoice();
  }

  Future<void> _trip(String kind) => _go(AppointmentForm(
        day: kind == 'collection' ? c.dueAt : c.outAt,
        client: _customer,
        kind: kind,
        contractId: c.id,
        vehicleId: c.vehicleId,
        address: _customer?.address,
      ));

  void _message(String key) {
    final total = _sale?.total ??
        app.applyTax(chargesTotal(contractCharges(c, seasons: _seasons).$3) * (1 - c.discountPct / 100)).$2;
    whatsapp(c.partyPhone!, contractMessage(c, key: key, total: total));
  }

  Widget _line(IconData icon, String k, String v, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 22, color: Theme.of(context).colorScheme.outline),
          const SizedBox(width: 16),
          Expanded(flex: 2, child: Text(k)),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(v,
                textAlign: TextAlign.end,
                style: TextStyle(color: color, fontWeight: color == null ? null : FontWeight.bold)),
          ),
        ]),
      );

  Widget _charges() {
    final cs = Theme.of(context).colorScheme;
    final (days, hours, lines) = contractCharges(c,
        at: c.closed ? c.returnedAt : (c.open && c.isOverdue() ? DateTime.now() : null),
        kmIn: c.kmIn,
        fuelIn: c.fuelIn,
        tank: _vehicle?.tank ?? 50,
        seasons: _seasons);
    final gross = chargesTotal(lines);
    final disc = r2(gross * c.discountPct / 100);
    final (tax, total) = app.applyTax(gross - disc);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.request_quote_rounded, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                  '${tr(c.closed ? 'charges' : (c.isOverdue() ? 'charges_so_far' : 'estimate'))}: $days ${tr('days')}${hours > 0 ? ' + $hours ${tr('hours')}' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ]),
          for (final l in lines)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(l.name),
              subtitle: Text(['${app.number(l.qty)} × ${app.money(l.price)}', if ((l.note ?? '').isNotEmpty) l.note!].join('  ·  ')),
              trailing: Text(app.money(l.total), style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          const Divider(),
          if (disc > 0) KV('${tr('discount')} ${app.number(c.discountPct)}%', '- ${app.money(disc)}'),
          if (tax > 0) KV(tr('tax'), app.money(tax)),
          KV(tr('total'), app.money(total), bold: true),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = _c;
    final cs = Theme.of(context).colorScheme;
    if (k == null) return Scaffold(appBar: BlueBar(), body: const Center(child: CircularProgressIndicator()));
    final s = _sale;
    final now = DateTime.now();
    final late = k.isOverdue(now);
    final allowed = k.kmDay > 0 ? k.kmDay * rentalPeriod(k.outAt, k.returnedAt ?? k.dueAt).$1 : 0;
    return Scaffold(
      appBar: BlueBar(
        title: Text('${tr('contract')} #${k.ticket}'),
        actions: [
          IconButton(
            tooltip: tr('print_contract'),
            icon: const Icon(Icons.print_rounded),
            onPressed: () => _guard(() => printContract(k)),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              switch (v) {
                case 'edit':
                  await _go(ContractForm(contract: k));
                case 'extend':
                  await _extend();
                case 'delivery':
                  await _trip('delivery');
                case 'collection':
                  await _trip('collection');
                case 'vehicle':
                  if (k.vehicleId != null) await _go(VehicleScreen(id: k.vehicleId!));
                case 'customer':
                  if (k.partyId != null) await _go(ClientScreen(id: k.partyId!));
                case 'fine':
                  await _go(FineForm(fine: Fine(date: now, vehicleId: k.vehicleId, plate: k.plate, contractId: k.id, partyId: k.partyId)));
                case 'deposit':
                  await _settleDeposit();
                case 'cancel':
                  await _cancel();
              }
            },
            itemBuilder: (_) => [
              if (k.live) PopupMenuItem(value: 'edit', child: Text(tr('edit_contract'))),
              if (k.open) PopupMenuItem(value: 'extend', child: Text(tr('extend'))),
              if (k.live) PopupMenuItem(value: 'delivery', child: Text(tr('book_delivery'))),
              if (k.live) PopupMenuItem(value: 'collection', child: Text(tr('book_collection'))),
              PopupMenuItem(value: 'vehicle', child: Text(tr('vehicle_file'))),
              if (k.partyId != null) PopupMenuItem(value: 'customer', child: Text(tr('client_file'))),
              if (!k.reserved && !k.cancelled) PopupMenuItem(value: 'fine', child: Text(tr('add_fine'))),
              if (k.closed && k.depositHeld > 0.004) PopupMenuItem(value: 'deposit', child: Text(tr('settle_deposit'))),
              if (!k.invoiced && !k.cancelled && !k.closed)
                PopupMenuItem(value: 'cancel', child: Text(tr(k.reserved ? 'cancel_reservation' : 'cancel_contract'))),
            ],
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
        if (widget.justOpened) ...[
          Icon(Icons.check_circle_rounded, size: 56, color: Colors.green.shade700),
          Text(tr(k.reserved ? 'reservation_saved' : 'contract_opened'),
              textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            FilledButton.tonalIcon(
              onPressed: () => _guard(() => printContract(k)),
              icon: const Icon(Icons.print_rounded),
              label: Text(tr('print_contract')),
            ),
            if ((k.partyPhone ?? '').isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => _message(k.reserved ? 'reservation_msg' : 'contract_msg'),
                icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                label: Text(tr('send_to_renter')),
              ),
          ]),
          const SizedBox(height: 8),
        ],
        if (k.cancelled)
          Card(
            color: cs.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(tr('cs_cancelled'), textAlign: TextAlign.center, style: TextStyle(color: cs.onErrorContainer)),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                PlateChip(k.plate ?? '', big: true),
                StatusPill(k.status, late: late),
                if (late) Text(overdueText(k, now), style: TextStyle(color: cs.error, fontWeight: FontWeight.bold)),
              ]),
              if ((k.vehicleTitle ?? '').isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(k.vehicleTitle!, style: Theme.of(context).textTheme.titleMedium),
              ],
              const SizedBox(height: 12),
              if (k.reserved) ...[
                FilledButton.icon(
                  onPressed: () => _go(ContractForm(contract: k, start: true)),
                  style: FilledButton.styleFrom(padding: const EdgeInsets.all(14), backgroundColor: statusColors['open']),
                  icon: const Icon(Icons.key_rounded),
                  label: Text(tr('start_rental')),
                ),
                if (k.isNoShow(now))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(tr('no_show_hint'), textAlign: TextAlign.center, style: TextStyle(color: cs.error)),
                  ),
              ],
              if (k.open) ...[
                FilledButton.icon(
                  onPressed: _return,
                  style: FilledButton.styleFrom(padding: const EdgeInsets.all(14), backgroundColor: statusColors['closed']),
                  icon: const Icon(Icons.assignment_return_rounded),
                  label: Text(tr('return_car')),
                ),
                const SizedBox(height: 6),
                Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
                  TextButton.icon(onPressed: _extend, icon: const Icon(Icons.more_time_rounded), label: Text(tr('extend'))),
                  if ((k.partyPhone ?? '').isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _message(late ? 'overdue_msg' : 'reminder_msg'),
                      icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                      label: Text(tr(late ? 'send_overdue' : 'send_reminder')),
                    ),
                ]),
              ],
            ]),
          ),
        ),
        Card(
          child: Column(children: [
            ListTile(
              leading: Icon(_customer?.blocked == true ? Icons.block_rounded : Icons.person_rounded,
                  color: _customer?.blocked == true ? cs.error : null),
              title: Text(k.partyName ?? '-'),
              subtitle: Text(_customer == null ? '' : renterLine(_customer!)),
              trailing: (k.partyPhone ?? '').isEmpty
                  ? null
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: tr('call_customer'),
                        icon: const Icon(Icons.call_rounded),
                        onPressed: () => launchUrl(Uri(scheme: 'tel', path: k.partyPhone)),
                      ),
                      IconButton(
                        tooltip: tr('whatsapp_chat'),
                        icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                        onPressed: () => _message(switch (k.status) {
                          'reserved' => 'reservation_msg',
                          'open' => late ? 'overdue_msg' : 'contract_msg',
                          _ => 'thanks_msg',
                        }),
                      ),
                    ]),
              onTap: k.partyId == null ? null : () => _go(ClientScreen(id: k.partyId!)),
            ),
            if ((k.driver2 ?? '').isNotEmpty)
              _line(Icons.people_alt_rounded, tr('second_driver'),
                  [k.driver2!, if ((k.driver2Licence ?? '').isNotEmpty) k.driver2Licence!].join('  ·  ')),
            _line(Icons.logout_rounded, tr('out_at'), [app.dateTime(k.outAt), if ((k.branchOut ?? '').isNotEmpty) k.branchOut!].join('  ·  ')),
            _line(Icons.event_rounded, tr('due_at'), [app.dateTime(k.dueAt), if ((k.branchIn ?? '').isNotEmpty) k.branchIn!].join('  ·  '),
                color: late ? cs.error : null),
            if (k.returnedAt != null) _line(Icons.login_rounded, tr('returned_at'), app.dateTime(k.returnedAt!)),
            if (!k.reserved)
              _line(Icons.speed_rounded, tr('mileage'), [
                '${app.number(k.kmOut)}${k.kmIn == null ? '' : ' → ${app.number(k.kmIn!)}'}\u00A0${tr('km')}',
                if (k.kmIn != null) '${tr('driven')} ${app.number(k.driven)}',
              ].join('  ·  ')),
            _line(Icons.route_rounded, tr('km_allowed'),
                k.kmDay > 0 ? '${app.number(allowed)}\u00A0${tr('km')}  ·  ${app.money(k.extraKm)} / ${tr('km')}' : tr('unlimited'),
                color: k.kmIn != null && k.kmDay > 0 && k.driven > allowed ? cs.error : null),
            if (!k.reserved) _line(Icons.local_gas_station_rounded, tr('fuel_level'), '${k.fuelOut}/8${k.fuelIn == null ? '' : ' → ${k.fuelIn}/8'}'),
            _line(Icons.sell_rounded, tr('prices'), [
              if (k.rateDay > 0) '${app.money(k.rateDay)} / ${tr('day')}',
              if (k.rateWeek > 0) '${app.money(k.rateWeek)} / ${tr('week')}',
              if (k.rateMonth > 0) '${app.money(k.rateMonth)} / ${tr('month')}',
            ].join('  ·  ')),
            if (k.deposit > 0)
              _line(Icons.savings_rounded, tr('deposit'), [
                '${app.money(k.deposit)} (${tr(k.depositMethod)})',
                if (k.depositUsed > 0) '${tr('used')} ${app.money(k.depositUsed)}',
                if (k.depositReturned > 0) '${tr('returned')} ${app.money(k.depositReturned)}',
              ].join('  ·  '),
                  color: k.closed && k.depositHeld > 0.004 ? const Color(0xFFEF6C00) : null),
            if (app.multiStaff && k.staffName != null) _line(Icons.support_agent_rounded, tr('agent'), k.staffName!),
            for (final t in _trips)
              ListTile(
                dense: true,
                leading: Icon(appointmentIcons[t.kind]),
                title: Text('${tr('kind_${t.kind}')}  ·  ${app.dateTime(t.start)}'),
                subtitle: Text([tr('st_${t.status}'), if (t.staffName != null) t.staffName!].join('  ·  ')),
              ),
            if ((k.note ?? '').isNotEmpty)
              ListTile(dense: true, leading: const Icon(Icons.notes_rounded), title: Text(k.note!)),
          ]),
        ),
        if (!k.cancelled) _charges(),
        if (s != null)
          Card(
            color: s.due > 0.004 ? cs.errorContainer.withValues(alpha: 0.4) : Colors.green.withValues(alpha: 0.08),
            child: ListTile(
              leading: const Icon(Icons.receipt_long_rounded),
              title: Text('${tr('invoice')} #${s.ticket}  ·  ${app.money(s.total)}'),
              subtitle: Text(s.due > 0.004 ? '${tr('due')}: ${app.money(s.due)}' : tr('paid_in_full')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _go(InvoiceScreen(id: s.id!)),
            ),
          )
        else if (k.closed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FilledButton.icon(
              onPressed: _invoice,
              icon: const Icon(Icons.receipt_long_rounded),
              label: Text(tr('make_invoice')),
            ),
          ),
        if (!k.reserved && !k.cancelled) ...[
          ConditionCard(title: tr('condition_out'), values: k.damageOut),
          if (k.photosOut.isNotEmpty) PhotoStrip(title: tr('photos_out'), paths: k.photosOut),
          if ((k.notesOut ?? '').isNotEmpty) Card(child: ListTile(title: Text(tr('notes_out')), subtitle: Text(k.notesOut!))),
        ],
        if (k.closed) ...[
          ConditionCard(title: tr('condition_in'), values: k.damageIn, before: k.damageOut),
          if (k.photosIn.isNotEmpty) PhotoStrip(title: tr('photos_in'), paths: k.photosIn),
          if ((k.notesIn ?? '').isNotEmpty) Card(child: ListTile(title: Text(tr('notes_in')), subtitle: Text(k.notesIn!))),
        ],
        if (_fines.isNotEmpty) ...[
          SectionTitle(tr('fines')),
          for (final f in _fines) FineTile(f, onTap: () => _go(FineForm(fine: f))),
        ],
      ]),
    );
  }
}

/// The car comes back: the time, odometer and fuel, its condition next to
/// how it went out, photos, and any damage to charge. Shows what the
/// rental now costs; saving closes the contract and makes the invoice.
class ReturnScreen extends StatefulWidget {
  const ReturnScreen({super.key, required this.contract, this.vehicle, this.seasons = const []});
  final Contract contract;
  final Vehicle? vehicle;
  final List<Season> seasons;

  @override
  State<ReturnScreen> createState() => _ReturnScreenState();
}

class _ReturnScreenState extends State<ReturnScreen> {
  Contract get c => widget.contract;
  late final _km = TextEditingController(text: numText(c.kmIn ?? c.kmOut));
  late final _notes = TextEditingController(text: c.notesIn ?? '');
  late DateTime _at = DateTime.now();
  late int _fuel = c.fuelIn ?? c.fuelOut;
  late Map<String, String> _damage = c.damageIn.isEmpty ? {...c.damageOut} : {...c.damageIn};
  late final List<String> _photos = [...c.photosIn];
  late final List<ContractItem> _items = [for (final i in c.items) i.copy()];
  late String? _branch = c.branchIn ?? c.branchOut;
  bool _saving = false;

  Contract _draft() => Contract(
        id: c.id,
        date: c.date,
        outAt: c.outAt,
        dueAt: c.dueAt,
        rateDay: c.rateDay,
        rateWeek: c.rateWeek,
        rateMonth: c.rateMonth,
        kmDay: c.kmDay,
        extraKm: c.extraKm,
        kmOut: c.kmOut,
        fuelOut: c.fuelOut,
        items: _items,
      );

  Future<void> _addDamage() async {
    final name = TextEditingController(text: [for (final p in _newSpots()) tr('dmg_$p')].join('، '));
    final price = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('add_damage_charge')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: InputDecoration(labelText: tr('description'))),
          const SizedBox(height: 12),
          NumField(controller: price, label: tr('amount'), autofocus: true),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('ok'))),
        ],
      ),
    );
    final amount = parseNum(price.text) ?? 0;
    if (ok != true || amount <= 0) return;
    setState(() => _items.add(ContractItem(
        name: '${tr('damage')}: ${name.text.trim().isEmpty ? tr('damage') : name.text.trim()}', kind: 'damage', price: amount.toDouble())));
  }

  Future<void> _addFee() async {
    final p = await pickProduct(context, rental: true);
    if (p == null) return;
    setState(() => _items.add(ContractItem(productId: p.id, name: p.name, kind: p.kind == 'part' ? 'once' : p.kind, price: p.price, cost: p.cost)));
  }

  List<String> _newSpots() => [
        for (final e in _damage.entries)
          if (e.value != 'ok' && !e.key.startsWith('item_') && c.damageOut[e.key] != e.value) e.key
      ];

  Future<void> _save() async {
    if (_saving) return;
    final km = (parseNum(_km.text) ?? 0).round();
    if (km < c.kmOut) {
      toast(context, tr('km_in_lower').replaceAll('{km}', app.number(c.kmOut)));
      return;
    }
    if (!_at.isAfter(c.outAt)) {
      toast(context, tr('due_after_out'));
      return;
    }
    setState(() => _saving = true);
    c
      ..returnedAt = _at
      ..kmIn = km
      ..fuelIn = _fuel
      ..damageIn = _damage
      ..notesIn = _notes.text.trim()
      ..photosIn = _photos
      ..branchIn = _branch
      ..items = _items;
    await Db.returnContract(c);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const gap = SizedBox(height: 12, width: 12);
    final km = (parseNum(_km.text) ?? 0).round();
    final d = _draft();
    final (days, hours, lines) =
        contractCharges(d, at: _at, kmIn: km, fuelIn: _fuel, tank: widget.vehicle?.tank ?? 50, seasons: widget.seasons);
    final gross = chargesTotal(lines);
    final disc = r2(gross * c.discountPct / 100);
    final (tax, total) = app.applyTax(gross - disc);
    final allowed = c.kmDay * days;
    final fresh = _newSpots();
    return Scaffold(
      appBar: BlueBar(
        title: Text('${tr('return_car')} · #${c.ticket}'),
        actions: [IconButton(onPressed: _saving ? null : _save, icon: const Icon(Icons.check_rounded))],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
          child: ListTile(
            leading: PlateChip(c.plate ?? ''),
            title: Text(c.partyName ?? ''),
            subtitle: Text('${tr('out_at')} ${app.dateTime(c.outAt)}  ·  ${tr('due_at')} ${app.dateTime(c.dueAt)}'),
          ),
        ),
        gap,
        Row(children: [
          Expanded(child: DateButton(label: tr('returned_at'), value: _at, time: true, onChanged: (x) => setState(() => _at = x ?? _at))),
          if (app.branches.isNotEmpty) ...[
            gap,
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: app.branches.contains(_branch) ? _branch : null,
                decoration: InputDecoration(labelText: tr('branch_in')),
                items: [for (final b in app.branches) DropdownMenuItem(value: b, child: Text(b))],
                onChanged: (x) => setState(() => _branch = x),
              ),
            ),
          ],
        ]),
        gap,
        NumField(controller: _km, label: '${tr('km_in')} (${tr('km')})', autofocus: true, onChanged: (_) => setState(() {})),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
          child: Text(
            [
              '${tr('km_out')} ${app.number(c.kmOut)}',
              '${tr('driven')} ${app.number((km - c.kmOut).clamp(0, 1 << 31))}',
              c.kmDay > 0 ? '${tr('km_allowed')} ${app.number(allowed)}' : tr('unlimited'),
            ].join('  ·  '),
            style: TextStyle(color: c.kmDay > 0 && km - c.kmOut > allowed ? cs.error : cs.outline),
          ),
        ),
        gap,
        FuelSlider(value: _fuel, onChanged: (f) => setState(() => _fuel = f), label: '${tr('fuel_level')} (${tr('out')} ${c.fuelOut}/8)'),
        gap,
        ConditionCard(title: tr('condition_in'), values: _damage, before: c.damageOut, onChanged: (m) => setState(() => _damage = m)),
        if (fresh.isNotEmpty)
          Card(
            color: cs.errorContainer.withValues(alpha: 0.4),
            child: ListTile(
              leading: Icon(Icons.car_crash_rounded, color: cs.error),
              title: Text(tr('new_damage_found')),
              subtitle: Text(fresh.map((p) => '${tr('dmg_$p')}: ${tr('dmg_${_damage[p]}')}').join('، ')),
              trailing: FilledButton.tonal(onPressed: _addDamage, child: Text(tr('charge'))),
            ),
          ),
        PhotoStrip(
          title: tr('photos_in'),
          paths: _photos,
          onAdd: () async {
            final p = await takeCarPhoto(context, 'in');
            if (p != null) setState(() => _photos.add(p));
          },
          onRemove: (p) => setState(() => _photos.remove(p)),
        ),
        TextField(controller: _notes, maxLines: 2, decoration: InputDecoration(labelText: tr('notes_in'))),
        gap,
        Card(
          color: cs.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: Text('${tr('charges')}: $days ${tr('days')}${hours > 0 ? ' + $hours ${tr('hours')}' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                IconButton(tooltip: tr('add_extra'), icon: const Icon(Icons.add_box_rounded), onPressed: _addFee),
                IconButton(tooltip: tr('add_damage_charge'), icon: const Icon(Icons.car_crash_rounded), onPressed: _addDamage),
              ]),
              for (final l in lines) KV('${l.name}  (${app.number(l.qty)} × ${app.money(l.price)})', app.money(l.total)),
              if (disc > 0) KV('${tr('discount')} ${app.number(c.discountPct)}%', '- ${app.money(disc)}'),
              if (tax > 0) KV(tr('tax'), app.money(tax)),
              const Divider(),
              KV(tr('total'), app.money(total), bold: true),
              if (c.depositHeld > 0) KV(tr('deposit_held'), app.money(c.depositHeld)),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          icon: const Icon(Icons.assignment_turned_in_rounded),
          label: Text(tr('close_and_invoice'), style: const TextStyle(fontSize: 18)),
        ),
      ]),
    );
  }
}
