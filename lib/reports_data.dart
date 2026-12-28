import 'app_state.dart';
import 'db.dart';
import 'models.dart';

/// A report section: a title and its (label, value) rows.
typedef Section = (String, List<(String, String)>);

/// The reports listed on the Reports page besides the summary and
/// commissions, which have their own screens.
const reportKinds = [
  'contracts_report',
  'fleet_report',
  'revenue_report',
  'fines_report',
  'deposits_report',
  'bookings_report',
  'staff_report',
  'clients_report',
  'sales_report',
  'product_profit',
  'tax_report',
  'expense_report',
  'purchase_report',
  'receivables',
  'payables',
  'inventory_report',
];

/// Reports that show the current state rather than a period.
const snapshotReports = {'receivables', 'payables', 'inventory_report', 'deposits_report'};

/// Rental reports shown first on the Reports page.
const rentalReports = [
  'contracts_report',
  'fleet_report',
  'revenue_report',
  'fines_report',
  'deposits_report',
  'bookings_report',
  'staff_report',
  'clients_report',
];

/// The kinds of invoice line, in the order the revenue report lists them.
const revenueKinds = ['rent', 'season', 'km', 'late', 'fuel', 'daily', 'once', 'damage', 'part'];

String now() => DateTime.now().toIso8601String();

double _n(Object? v) => (v as num?)?.toDouble() ?? 0;
String _m(Object? v) => app.money(_n(v));
String _pct(double part, double whole) => whole == 0 ? '' : ' (${(part / whole * 100).toStringAsFixed(1)}%)';

/// The financial summary: sales, profit, purchases and balances.
List<Section> summarySections(Report r) => [
      (tr('sales'), [
        (tr('invoices_count'), '${r.count}'),
        (tr('sales'), app.money(r.sales)),
        (tr('discount'), app.money(r.discount)),
        (tr('tax'), app.money(r.tax)),
        (tr('revenue'), app.money(r.sales - r.tax)),
        (tr('collected'), app.money(r.collected)),
      ]),
      (tr('profit'), [
        (tr('revenue'), app.money(r.sales - r.tax)),
        if (r.cogs > 0) (tr('cogs'), '- ${app.money(r.cogs)}'),
        (tr('gross_profit'), app.money(r.gross)),
        (tr('expenses'), '- ${app.money(r.expenses)}'),
        (tr('net_profit'), app.money(r.net)),
      ]),
      (tr('purchases'), [(tr('purchases'), app.money(r.purchases))]),
      (tr('balance'), [
        (tr('receivable'), app.money(r.receivable)),
        (tr('payable'), app.money(r.payable)),
        (tr('stock_cost'), app.money(r.stockCost)),
        (tr('stock_value'), app.money(r.stockValue)),
      ]),
      if (r.top.isNotEmpty)
        (tr('top_products'), [for (final t in r.top) ('${t.$1} (${app.number(t.$2)})', app.money(t.$3))]),
      if (r.expenseByCategory.isNotEmpty)
        (tr('expenses_by_cat'), [
          for (final e in r.expenseByCategory) (e.$1 == maintenanceCategory ? tr('maintenance') : e.$1, app.money(e.$2)),
        ]),
    ];

/// The report title with its date or period, for the PDF.
String reportTitle(String kind, DateTime from, DateTime to) => snapshotReports.contains(kind)
    ? '${tr(kind)} ${app.date(DateTime.now())}'
    : '${tr(kind)} ${app.date(from)} - ${app.date(to.subtract(const Duration(days: 1)))}';

/// The sections of report [kind] for [from]..[to] (to exclusive).
Future<List<Section>> reportSections(String kind, DateTime from, DateTime to) async {
  final d = await Db.db;
  final a = [from.toIso8601String(), to.toIso8601String()];
  switch (kind) {
    case 'financial_summary':
      return summarySections(await Db.report(from, to));

    case 'sales_report':
      final (series, monthly) = await Db.series(from, to);
      final totals = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(total) t, SUM(tax) x, SUM(discount) dis, SUM(paid) p '
              'FROM sales WHERE voided=0 AND date>=? AND date<?',
              a))
          .first;
      final byMethod = await d.rawQuery(
          "SELECT COALESCE(NULLIF(method,''),'cash') k, COUNT(*) c, SUM(total) t FROM sales "
          'WHERE voided=0 AND date>=? AND date<? GROUP BY k ORDER BY t DESC',
          a);
      final byCustomer = await d.rawQuery(
          'SELECT p.name k, COUNT(*) c, SUM(s.total) t FROM sales s LEFT JOIN parties p ON p.id=s.party_id '
          'WHERE s.voided=0 AND s.date>=? AND s.date<? GROUP BY s.party_id ORDER BY t DESC LIMIT 50',
          a);
      final voided = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(total) t FROM sales WHERE voided=1 AND date>=? AND date<?', a))
          .first;
      final count = (totals['c'] as int?) ?? 0;
      return [
        (tr('sales'), [
          (tr('invoices_count'), '$count'),
          (tr('total'), _m(totals['t'])),
          (tr('discount'), _m(totals['dis'])),
          (tr('tax'), _m(totals['x'])),
          (tr('collected'), _m(totals['p'])),
          (tr('due'), app.money(_n(totals['t']) - _n(totals['p']))),
          (tr('avg_invoice'), app.money(count == 0 ? 0 : _n(totals['t']) / count)),
        ]),
        (tr(monthly ? 'sales_by_month' : 'sales_by_day'), [
          for (final x in series)
            if (x.$2 != 0) (monthly ? '${x.$1.year}/${x.$1.month.toString().padLeft(2, '0')}' : app.date(x.$1), app.money(x.$2)),
        ]),
        (tr('by_method'), [for (final r in byMethod) ('${tr(r['k'] as String)} (${r['c']})', _m(r['t']))]),
        (tr('by_customer'), [
          for (final r in byCustomer) ('${(r['k'] as String?) ?? tr('walk_in')} (${r['c']})', _m(r['t'])),
        ]),
        (tr('voided'), [(tr('invoices_count'), '${voided['c'] ?? 0}'), (tr('total'), _m(voided['t']))]),
      ];

    case 'product_profit':
      final rows = await d.rawQuery(
          'SELECT i.name, SUM(i.qty) q, SUM(${Db.netLine}) t, SUM(i.qty*i.cost) c '
          'FROM sale_items i JOIN sales s ON s.id=i.sale_id WHERE s.voided=0 AND s.date>=? AND s.date<? '
          'GROUP BY i.name ORDER BY (t-c) DESC',
          a);
      var revenue = 0.0, cost = 0.0;
      for (final r in rows) {
        revenue += _n(r['t']);
        cost += _n(r['c']);
      }
      return [
        (tr('profit'), [
          (tr('revenue'), app.money(revenue)),
          (tr('cogs'), app.money(cost)),
          (tr('gross_profit'), app.money(revenue - cost) + _pct(revenue - cost, revenue)),
        ]),
        (tr('profit_by_product'), [
          for (final r in rows)
            ('${r['name']} (${app.number(_n(r['q']))})',
                app.money(_n(r['t']) - _n(r['c'])) + _pct(_n(r['t']) - _n(r['c']), _n(r['t']))),
        ]),
      ];

    case 'tax_report':
      final t = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(total) t, SUM(tax) x FROM sales WHERE voided=0 AND date>=? AND date<?', a))
          .first;
      final monthly = to.difference(from).inDays > 62;
      final len = monthly ? 7 : 10;
      final rows = await d.rawQuery(
          'SELECT substr(date,1,$len) k, SUM(total) t, SUM(tax) x FROM sales '
          'WHERE voided=0 AND date>=? AND date<? GROUP BY k ORDER BY k',
          a);
      return [
        (tr('tax_report'), [
          (tr('invoices_count'), '${t['c'] ?? 0}'),
          (tr('taxable_amount'), app.money(_n(t['t']) - _n(t['x']))),
          (tr('tax'), _m(t['x'])),
          (tr('total_with_tax'), _m(t['t'])),
          if (app.taxNumber.isNotEmpty) (tr(app.country == 'SA' ? 'vat_number' : 'tax_number'), app.taxNumber),
        ]),
        (tr(monthly ? 'tax_by_month' : 'tax_by_day'), [
          for (final r in rows)
            ((r['k'] as String).replaceAll('-', '/'), '${_m(r['x'])}  /  ${app.money(_n(r['t']) - _n(r['x']))}'),
        ]),
      ];

    case 'expense_report':
      final byCat = await d.rawQuery(
          "SELECT COALESCE(NULLIF(category,''),'-') c, COUNT(*) n, SUM(amount) t FROM expenses "
          'WHERE date>=? AND date<? GROUP BY c ORDER BY t DESC',
          a);
      final all = await d.rawQuery(
          'SELECT date, category, note, amount FROM expenses WHERE date>=? AND date<? ORDER BY date DESC', a);
      final total = byCat.fold(0.0, (s, r) => s + _n(r['t']));
      return [
        (tr('expenses_by_cat'), [
          for (final r in byCat) ('${r['c']} (${r['n']})', _m(r['t']) + _pct(_n(r['t']), total)),
          (tr('total'), app.money(total)),
        ]),
        (tr('expenses'), [
          for (final r in all)
            ([
              app.date(DateTime.parse(r['date'] as String)),
              if ((r['category'] as String? ?? '').isNotEmpty) r['category'],
              if ((r['note'] as String? ?? '').isNotEmpty) r['note'],
            ].join(' · '), _m(r['amount'])),
        ]),
      ];

    case 'purchase_report':
      final bySupplier = await d.rawQuery(
          'SELECT p.name k, COUNT(*) c, SUM(u.total) t, SUM(u.paid) p FROM purchases u '
          'LEFT JOIN parties p ON p.id=u.party_id WHERE u.date>=? AND u.date<? GROUP BY u.party_id ORDER BY t DESC',
          a);
      final top = await d.rawQuery(
          'SELECT i.name, SUM(i.qty) q, SUM(i.qty*i.cost) t FROM purchase_items i JOIN purchases u ON u.id=i.purchase_id '
          'WHERE u.date>=? AND u.date<? GROUP BY i.name ORDER BY t DESC LIMIT 50',
          a);
      final total = bySupplier.fold(0.0, (s, r) => s + _n(r['t']));
      final paid = bySupplier.fold(0.0, (s, r) => s + _n(r['p']));
      return [
        (tr('purchases'), [
          (tr('invoices_count'), '${bySupplier.fold(0, (s, r) => s + ((r['c'] as int?) ?? 0))}'),
          (tr('total'), app.money(total)),
          (tr('paid'), app.money(paid)),
          (tr('due'), app.money(total - paid)),
        ]),
        (tr('by_supplier'), [
          for (final r in bySupplier) ('${(r['k'] as String?) ?? '-'} (${r['c']})', _m(r['t'])),
        ]),
        (tr('items'), [for (final r in top) ('${r['name']} (${app.number(_n(r['q']))})', _m(r['t']))]),
      ];

    case 'contracts_report':
      // Contracts that started in the period, and how they went.
      final t = (await d.rawQuery(
              "SELECT COUNT(*) c, SUM(CASE WHEN status='cancelled' THEN 1 ELSE 0 END) x, "
              "SUM(CASE WHEN status='closed' THEN 1 ELSE 0 END) cl, "
              "SUM(CASE WHEN status='closed' THEN julianday(returned_at)-julianday(out_at) END) dd, "
              "SUM(CASE WHEN status='closed' AND returned_at>due_at THEN 1 ELSE 0 END) lt, "
              "SUM(CASE WHEN status IN ('open','closed') THEN (CASE WHEN km_in IS NULL THEN 0 ELSE km_in-km_out END) END) km "
              'FROM contracts WHERE out_at>=? AND out_at<?',
              a))
          .first;
      final billed = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(s.total) t, SUM(s.total-s.tax) r FROM sales s WHERE s.voided=0 AND s.contract_id IS NOT NULL '
              'AND s.date>=? AND s.date<?',
              a))
          .first;
      final live = await Db.contracts(statuses: ['open', 'reserved'], limit: 500);
      final now = DateTime.now();
      final count = (t['c'] as int?) ?? 0;
      final closed = _n(t['cl']);
      final days = _n(t['dd']);
      final invoices = (billed['c'] as int?) ?? 0;
      return [
        (tr('contracts_report'), [
          (tr('contracts_started'), '$count'),
          (tr('cs_closed'), app.number(closed)),
          (tr('cs_cancelled'), '${app.number(_n(t['x']))}${_pct(_n(t['x']), count.toDouble())}'),
          (tr('days_rented'), app.number((days * 10).roundToDouble() / 10)),
          (tr('avg_rental'), closed == 0 ? '-' : '${app.number((days / closed * 10).roundToDouble() / 10)} ${tr('days')}'),
          (tr('returned_late'), '${app.number(_n(t['lt']))}${_pct(_n(t['lt']), closed)}'),
          (tr('km_driven'), '${app.number(_n(t['km']))} ${tr('km')}'),
          (tr('contract_invoices'), '$invoices  ·  ${_m(billed['t'])}'),
          (tr('avg_per_day'), app.money(days <= 0 ? 0 : _n(billed['r']) / days)),
        ]),
        (tr('on_rent'), [
          (tr('on_rent'), '${live.where((c) => c.open).length}'),
          (tr('reservations'), '${live.where((c) => c.reserved).length}'),
          (tr('cs_overdue'), '${live.where((c) => c.isOverdue(now)).length}'),
          (tr('deposits_held'), app.money(await Db.depositsHeld())),
        ]),
        (tr('cs_overdue'), [
          for (final c in live.where((c) => c.isOverdue(now)))
            ('#${c.ticket}  ${c.plate ?? ''}  ${c.partyName ?? ''}${(c.partyPhone ?? '').isEmpty ? '' : ' (${c.partyPhone})'}',
                app.dateTime(c.dueAt)),
        ]),
        (tr('due_today'), [
          for (final c in live.where((c) => c.dueToday(now))) ('#${c.ticket}  ${c.plate ?? ''}  ${c.partyName ?? ''}', app.dateTime(c.dueAt)),
        ]),
        (tr('reservations'), [
          for (final c in live.where((c) => c.reserved)) ('#${c.ticket}  ${c.plate ?? ''}  ${c.partyName ?? ''}', app.dateTime(c.outAt)),
        ]),
      ];

    case 'revenue_report':
      // What the company billed: rent, extras, fees, kilometres, fuel, damage.
      final byKind = await d.rawQuery(
          "SELECT COALESCE(i.kind, 'once') k, COUNT(*) n, SUM(${Db.netLine}) t, SUM(i.qty*i.cost) c "
          'FROM sale_items i JOIN sales s ON s.id=i.sale_id WHERE s.voided=0 AND s.date>=? AND s.date<? GROUP BY k',
          a);
      final extras = await d.rawQuery(
          "SELECT i.name n, COUNT(*) c, SUM(${Db.netLine}) t FROM sale_items i JOIN sales s ON s.id=i.sale_id "
          "WHERE s.voided=0 AND i.kind IN ('daily','once') AND s.date>=? AND s.date<? GROUP BY i.name ORDER BY t DESC LIMIT 30",
          a);
      final total = byKind.fold(0.0, (x, r) => x + _n(r['t']));
      return [
        (tr('revenue_report'), [
          for (final k in revenueKinds)
            for (final r in byKind.where((r) => r['k'] == k)) ('${tr('rk_$k')} (${r['n']})', _m(r['t']) + _pct(_n(r['t']), total)),
          (tr('total'), app.money(total)),
        ]),
        (tr('top_extras'), [for (final r in extras) ('${r['n']} (${r['c']})', _m(r['t']))]),
      ];

    case 'fleet_report':
      // Each car in the period: days out, share of the period, revenue, maintenance and what is left.
      final cars = await Db.vehicles();
      final periodDays = to.difference(from).inHours / 24;
      final rows = <(Vehicle, double, double, double)>[];
      for (final v in cars) {
        final cs = await d.rawQuery(
            "SELECT out_at, COALESCE(returned_at, CASE WHEN status='open' THEN ? ELSE due_at END) e FROM contracts "
            "WHERE vehicle_id=? AND status IN ('open','closed') AND out_at<? "
            "AND COALESCE(returned_at, CASE WHEN status='open' THEN ? ELSE due_at END)>?",
            [now(), v.id, to.toIso8601String(), now(), from.toIso8601String()]);
        var days = 0.0;
        for (final r in cs) {
          final s = DateTime.parse(r['out_at'] as String);
          final e = DateTime.parse(r['e'] as String);
          final a1 = s.isBefore(from) ? from : s;
          final b1 = e.isAfter(to) ? to : e;
          if (b1.isAfter(a1)) days += b1.difference(a1).inMinutes / 1440;
        }
        final st = await Db.vehicleStats(v.id!, from: from, to: to);
        rows.add((v, days, st.revenue, st.maintenance));
      }
      rows.sort((x, y) => (y.$3 - y.$4).compareTo(x.$3 - x.$4));
      final totalDays = rows.fold(0.0, (x, r) => x + r.$2);
      final rented = cars.where((v) => v.status != 'out').length;
      final byCat = <String, (double, int)>{};
      for (final r in rows) {
        final o = byCat[r.$1.category] ?? (0.0, 0);
        byCat[r.$1.category] = (o.$1 + r.$2, o.$2 + 1);
      }
      String util(double days, int n) => periodDays <= 0 || n == 0 ? '-' : '${(days / (periodDays * n) * 100).toStringAsFixed(0)}%';
      final papers = cars.where((v) => v.expiring(app.expiryWarnDays).isNotEmpty).toList();
      final service = cars.where((v) => v.serviceDue()).toList();
      return [
        (tr('vehicles'), [
          (tr('all_vehicles'), '${cars.length}'),
          for (final s in ['available', 'rented', 'reserved', 'maintenance', 'out'])
            (tr('vs_$s'), '${cars.where((v) => v.state == s).length}'),
          (tr('days_rented'), app.number((totalDays * 10).roundToDouble() / 10)),
          (tr('utilisation'), util(totalDays, rented)),
        ]),
        (tr('by_category'), [
          for (final e in byCat.entries) ('${tr('cat_${e.key}')} (${e.value.$2})', util(e.value.$1, e.value.$2)),
        ]),
        (tr('profit_by_car'), [
          for (final r in rows)
            ('${r.$1.plate}  ${r.$1.title}',
                '${app.number((r.$2 * 10).roundToDouble() / 10)} ${tr('days')} (${util(r.$2, 1)})  ·  ${app.money(r.$3)}'
                    '${r.$4 > 0 ? '  ·  - ${app.money(r.$4)}' : ''}  ·  ${tr('net')} ${app.money(r.$3 - r.$4)}'),
        ]),
        (tr('papers_expiring'), [
          for (final v in papers)
            for (final e in v.expiring(app.expiryWarnDays)) ('${v.plate}  ${tr('paper_${e.$1}')}', app.date(e.$2)),
        ]),
        (tr('service_due'), [
          for (final v in service)
            ('${v.plate}  ${v.title}', [
              if (v.nextServiceKm != null) '${app.number(v.nextServiceKm!)} ${tr('km')}',
              if (v.nextServiceDate != null) app.date(v.nextServiceDate!),
            ].join('  ·  ')),
        ]),
      ];

    case 'fines_report':
      final list = await Db.fines(from: from, to: to);
      final open = await Db.fines(status: 'open');
      double sum(Iterable<Fine> f) => f.fold(0.0, (x, y) => x + y.amount);
      final byCar = <String, (int, double)>{};
      for (final f in list) {
        final o = byCar[f.plate ?? '-'] ?? (0, 0.0);
        byCar[f.plate ?? '-'] = (o.$1 + 1, o.$2 + f.amount);
      }
      return [
        (tr('fines_report'), [
          (tr('fines'), '${list.length}  ·  ${app.money(sum(list))}'),
          for (final s in Fine.statuses)
            (tr('fs_$s'), '${list.where((f) => f.status == s).length}  ·  ${app.money(sum(list.where((f) => f.status == s)))}'),
        ]),
        (tr('by_vehicle'), [for (final e in byCar.entries) ('${e.key} (${e.value.$1})', app.money(e.value.$2))]),
        (tr('fs_open'), [
          for (final f in open)
            ('${app.date(f.date)}  ${f.plate ?? ''}  ${f.partyName ?? tr('fine_no_contract')}', app.money(f.amount)),
        ]),
      ];

    case 'deposits_report':
      final held = await d.rawQuery(
          "SELECT c.id, c.status, c.deposit, c.deposit_used u, c.deposit_returned r, p.name n, v.plate pl FROM contracts c "
          'LEFT JOIN parties p ON p.id=c.party_id LEFT JOIN vehicles v ON v.id=c.vehicle_id '
          "WHERE c.status IN ('open','closed') AND c.deposit>c.deposit_used+c.deposit_returned ORDER BY c.status DESC, c.id");
      return [
        (tr('deposits_held'), [
          (tr('total'), app.money(await Db.depositsHeld())),
          for (final r in held)
            ('#${ticketOf(r['id'] as int)}  ${r['pl'] ?? ''}  ${r['n'] ?? ''}  ·  ${tr('cs_${r['status']}')}',
                app.money(_n(r['deposit']) - _n(r['u']) - _n(r['r']))),
        ]),
      ];

    case 'bookings_report':
      final byStatus = await d.rawQuery(
          'SELECT kind k, status s, COUNT(*) c FROM appointments WHERE start>=? AND start<? GROUP BY kind, status', a);
      final byStaff = await d.rawQuery(
          "SELECT COALESCE(st.name, '-') n, COUNT(*) c, SUM(CASE WHEN a.status='done' THEN 1 ELSE 0 END) ok "
          'FROM appointments a LEFT JOIN staff st ON st.id=a.staff_id WHERE a.start>=? AND a.start<? '
          'GROUP BY a.staff_id ORDER BY ok DESC',
          a);
      int count(String k, String st) =>
          byStatus.where((r) => r['k'] == k && r['s'] == st).fold(0, (x, r) => x + (r['c'] as int));
      return [
        for (final k in Appointment.kinds)
          (tr('kind_$k'), [
            for (final st in Appointment.statuses)
              if (count(k, st) > 0) (tr('st_$st'), '${count(k, st)}'),
          ]),
        (tr('staff'), [
          for (final r in byStaff) ('${r['n']}', '${r['c']}  ·  ${tr('st_done')} ${r['ok']}'),
        ]),
      ];

    case 'staff_report':
      // Per staff member: invoices made and what they brought in.
      final money = await d.rawQuery(
          "SELECT COALESCE(st.name, '-') n, COUNT(*) c, SUM(s.total-s.tax) r "
          'FROM sales s LEFT JOIN staff st ON st.id=s.staff_id WHERE s.voided=0 AND s.date>=? AND s.date<? '
          'GROUP BY s.staff_id ORDER BY r DESC',
          a);
      final staff = await Db.staff();
      final com = await Db.commissions(from, to);
      return [
        (tr('agent'), [
          for (final r in money) ('${r['n']} (${r['c']})', _m(r['r'])),
        ]),
        if (com.any((c) => c.commission > 0))
          (tr('commissions'), [for (final c in com) if (c.commission > 0) (c.name, app.money(c.commission))]),
        (tr('staff'), [
          for (final st in staff) ('${st.name} · ${tr('role_${st.role}')}', st.salary > 0 ? app.money(st.salary) : ''),
          if (staff.any((x) => x.salary > 0))
            (tr('salary'), app.money(staff.fold(0.0, (x, st) => x + st.salary))),
        ]),
      ];

    case 'clients_report':
      final top = await d.rawQuery(
          'SELECT p.name n, p.code f, COUNT(s.id) c, SUM(s.total) t, p.balance b FROM sales s '
          'JOIN parties p ON p.id=s.party_id WHERE s.voided=0 AND s.date>=? AND s.date<? '
          'GROUP BY s.party_id ORDER BY t DESC LIMIT 30',
          a);
      final all = (await d.rawQuery("SELECT COUNT(*) c FROM parties WHERE kind='C'")).first;
      final active = (await d.rawQuery(
              'SELECT COUNT(DISTINCT party_id) c FROM sales WHERE voided=0 AND party_id IS NOT NULL AND date>=? AND date<?', a))
          .first;
      final prepaid = (await d.rawQuery("SELECT SUM(-balance) t FROM parties WHERE kind='C' AND balance<0")).first;
      final topups = (await d.rawQuery(
              "SELECT SUM(CASE WHEN kind='topup' THEN amount ELSE 0 END) t, SUM(CASE WHEN kind='bonus' THEN amount ELSE 0 END) b "
              'FROM payments WHERE date>=? AND date<?',
              a))
          .first;
      return [
        (tr('clients'), [
          (tr('all_clients'), '${all['c'] ?? 0}'),
          (tr('active_clients'), '${active['c'] ?? 0}'),
          (tr('prepaid_total'), _m(prepaid['t'])),
          (tr('topups'), _m(topups['t'])),
          (tr('bonus_given'), _m(topups['b'])),
        ]),
        (tr('top_clients'), [
          for (final r in top)
            ('${r['n']}${r['f'] == null ? '' : ' #${r['f']}'} (${r['c']})', '${_m(r['t'])}  ·  ${tr('balance')} ${_m(r['b'])}'),
        ]),
      ];

    case 'receivables':
    case 'payables':
      final rows = await d.rawQuery(
          'SELECT name, phone, kind, balance FROM parties WHERE kind IN (${kind == 'receivables' ? "'C'" : "'S'"}) '
          'AND balance>0.004 ORDER BY balance DESC');
      final total = rows.fold(0.0, (s, r) => s + _n(r['balance']));
      return [
        (tr(kind), [
          (tr(kind == 'receivables' ? 'clients' : 'suppliers'), '${rows.length}'),
          (tr('total'), app.money(total)),
        ]),
        (tr('balance'), [
          for (final r in rows)
            ([
              r['name'],
              if ((r['phone'] as String? ?? '').isNotEmpty) r['phone'],
            ].join(' · '), _m(r['balance'])),
        ]),
      ];

    case 'inventory_report':
      final byCat = await d.rawQuery(
          "SELECT COALESCE(NULLIF(category,''),'-') c, COUNT(*) n, SUM(stock*cost) k, SUM(stock*price) v "
          'FROM products WHERE active=1 AND track_stock=1 AND stock>0 GROUP BY c ORDER BY k DESC');
      final low = await Db.products(lowOnly: true);
      final out = await d.rawQuery(
          'SELECT COUNT(*) c FROM products WHERE active=1 AND track_stock=1 AND stock<=0');
      final cost = byCat.fold(0.0, (s, r) => s + _n(r['k']));
      final value = byCat.fold(0.0, (s, r) => s + _n(r['v']));
      return [
        (tr('inventory'), [
          (tr('stock_cost'), app.money(cost)),
          (tr('stock_value'), app.money(value)),
          (tr('expected_profit'), app.money(value - cost)),
          (tr('out_of_stock'), '${out.first['c'] ?? 0}'),
        ]),
        (tr('stock_by_cat'), [
          for (final r in byCat) ('${r['c']} (${r['n']})', '${_m(r['k'])}  /  ${_m(r['v'])}'),
        ]),
        (tr('low_stock'), [
          for (final p in low) (p.name, '${app.number(p.stock)}${p.unit == null || p.unit!.isEmpty ? '' : ' ${p.unit}'}'),
        ]),
      ];
  }
  return const [];
}
