import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'app_state.dart';
import 'db.dart';
import 'models.dart';
import 'receipt.dart';
import 'rental.dart';
import 'screens/pdf_preview.dart';

/// A4 papers for customers: the rental agreement and the statement.
/// They use the print language from Settings, which can differ from the app's.

pw.Font? _lalezar;
Future<pw.Font> _titleFont(String lang) async => lang == 'ar'
    ? _lalezar ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Lalezar-Regular.ttf'))
    : cairoFont();

const _accent = PdfColor.fromInt(0xFF00695C);
const _line = PdfColor.fromInt(0xFFCFE3DF);
const _shade = PdfColor.fromInt(0xFFF1F8F6);
const _small = pw.TextStyle(fontSize: 9, color: PdfColors.grey700);
const _normal = pw.TextStyle(fontSize: 10.5);
const _bold = pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold);
const _head = pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white, wordSpacing: 1.8);

/// Everything a printout needs about who and when.
class PrintContext {
  final Party? client;
  final DateTime date;
  final String lang;
  PrintContext(this.client, this.date, {String? lang}) : lang = lang ?? app.printLang;

  String t(String key) => app.tIn(lang, key);
  bool get rtl => lang == 'ar';
}

pw.Widget _letterhead(PrintContext c, pw.Font title) {
  final logo = logoImage();
  final store = app.storeName.isEmpty ? c.t('app') : app.storeName;
  return pw.Column(children: [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(store, style: pw.TextStyle(font: title, fontSize: 18, color: _accent)),
          if (app.storeNameAlt.isNotEmpty) pw.Text(app.storeNameAlt, style: _bold.copyWith(color: _accent)),
          if (app.storeAddress.isNotEmpty) pw.Text(app.storeAddress, style: _small),
          if (app.storePhone.isNotEmpty) pw.Text(app.storePhone, style: _small),
          if (app.taxNumber.isNotEmpty) pw.Text('${c.t('vat_number')}: ${app.taxNumber}', style: _small),
        ]),
      ),
      if (logo != null) pw.Image(logo, height: 70, width: 120, fit: pw.BoxFit.contain),
    ]),
    pw.SizedBox(height: 10),
    pw.Container(height: 2, color: _accent),
  ]);
}

pw.Widget _titleBand(String text, pw.Font title) => pw.Container(
      margin: const pw.EdgeInsets.symmetric(vertical: 10),
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      alignment: pw.Alignment.center,
      decoration: pw.BoxDecoration(color: _shade, borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Text(text, style: pw.TextStyle(font: title, fontSize: 17, color: _accent)),
    );

pw.Widget _kv(String k, String v) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
        pw.Text('$k: ', style: _small),
        pw.Flexible(child: pw.Text(v, style: _bold)),
      ]),
    );

/// The customer: who the paper is for.
pw.Widget _clientBox(PrintContext c, {String? number, List<(String, String)> extra = const []}) {
  final p = c.client;
  return pw.Container(
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(4)),
    child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(
        flex: 3,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          if (p != null) _kv(c.t('customer'), p.name),
          if ((p?.code ?? '').isNotEmpty) _kv(c.t('client_no'), p!.code!),
          if ((p?.contact ?? '').isNotEmpty) _kv(c.t('contact_person'), p!.contact!),
          if ((p?.vatNo ?? '').isNotEmpty) _kv(c.t('vat_number'), p!.vatNo!),
          if ((p?.phone ?? '').isNotEmpty) _kv(c.t('phone'), p!.phone!),
          if ((p?.address ?? '').isNotEmpty) _kv(c.t('address'), p!.address!),
        ]),
      ),
      pw.Expanded(
        flex: 2,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          if (number != null) _kv(c.t('number'), number),
          _kv(c.t('date'), app.date(c.date)),
          for (final e in extra) _kv(e.$1, e.$2),
        ]),
      ),
    ]),
  );
}

pw.Widget _signatures(PrintContext c) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 36),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
        pw.Container(
          width: 110,
          height: 70,
          alignment: pw.Alignment.center,
          decoration:
              pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(40)),
          child: pw.Text(c.t('stamp'), style: _small),
        ),
      ]),
    );

Future<Uint8List> _page(PrintContext c, String heading, List<pw.Widget> Function(pw.Font title) body,
    {String? number, List<(String, String)> extra = const [], pw.Widget? signatures}) async {
  final font = await cairoFont();
  final title = await _titleFont(c.lang);
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font), title: heading);
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 28),
    textDirection: c.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    header: (ctx) => ctx.pageNumber == 1
        ? pw.SizedBox()
        : pw.Text('${c.client?.name ?? ''}  •  $heading', style: _small),
    footer: (ctx) => pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line, width: 0.5))),
      child: pw.Row(children: [
        pw.Expanded(child: pw.Text(app.receiptFooter, style: _small)),
        pw.Text(c.t('page'), style: _small),
        pw.SizedBox(width: 4),
        pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: _small, textDirection: pw.TextDirection.ltr),
      ]),
    ),
    build: (_) => [
      _letterhead(c, title),
      _titleBand(heading, title),
      _clientBox(c, number: number, extra: extra),
      pw.SizedBox(height: 12),
      ...body(title),
      signatures ?? _signatures(c),
    ],
  ));
  return doc.save();
}

pw.Widget _cell(String text, {int flex = 2, pw.TextStyle? style, bool num = false}) => pw.Expanded(
      flex: flex,
      child: pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: pw.Text(text, style: style ?? _normal, textAlign: num ? pw.TextAlign.end : pw.TextAlign.start),
      ),
    );

pw.Widget _total(String k, String v, {bool strong = false}) => pw.Container(
      padding: pw.EdgeInsets.symmetric(horizontal: 8, vertical: strong ? 6 : 3),
      color: strong ? _accent : null,
      child: pw.Row(children: [
        pw.Expanded(child: pw.Text(k, style: strong ? _head.copyWith(fontSize: 11) : _normal)),
        pw.Text(v, style: strong ? _head.copyWith(fontSize: 11) : _normal),
      ]),
    );

/// A customer's statement: their invoices, what was paid, and payments and
/// prepaid credit on account, with the balance.
Future<Uint8List> statementPdf(Party p) async {
  final c = PrintContext(p, DateTime.now());
  final rows = (await Db.partyLedger(p)).reversed.toList();
  final head = _head;
  return _page(
    c,
    c.t('customer_statement'),
    extra: [(c.t('balance'), app.money(p.balance))],
    signatures: _signatures(c),
    (title) => [
      pw.Container(
        color: _accent,
        child: pw.Row(children: [
          _cell(c.t('date'), flex: 3, style: head),
          _cell(c.t('description'), flex: 5, style: head),
          _cell(c.t('total'), flex: 3, style: head, num: true),
          _cell(c.t('paid'), flex: 3, style: head, num: true),
        ]),
      ),
      for (var i = 0; i < rows.length; i++)
        pw.Container(
          decoration: pw.BoxDecoration(
            color: i.isOdd ? _shade : null,
            border: const pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5)),
          ),
          child: pw.Row(children: [
            _cell(app.date(DateTime.parse(rows[i]['date'] as String)), flex: 3),
            _cell(
                switch (rows[i]['type']) {
                  'sale' => '${c.t('invoice')} #${ticketOf(rows[i]['id'] as int)}',
                  'charge' => '${c.t('fine')} ${rows[i]['note'] ?? ''}',
                  'topup' => c.t('top_up'),
                  'bonus' => c.t('top_up_bonus'),
                  _ => c.t('payment'),
                },
                flex: 5),
            _cell(rows[i]['type'] == 'sale' || rows[i]['type'] == 'charge' ? app.money((rows[i]['amount'] as num).toDouble()) : '',
                flex: 3, num: true),
            _cell(
                rows[i]['type'] == 'charge'
                    ? ''
                    : app.money(((rows[i]['type'] == 'sale' ? rows[i]['paid'] : rows[i]['amount']) as num?)?.toDouble() ?? 0),
                flex: 3,
                num: true),
          ]),
        ),
      pw.SizedBox(height: 14),
      pw.Row(children: [
        pw.Expanded(child: pw.SizedBox()),
        pw.SizedBox(
          width: 230,
          child: _total(p.balance >= 0 ? c.t('client_owes') : c.t('credit_balance'), app.money(p.balance.abs()), strong: true),
        ),
      ]),
    ],
  );
}

/// Opens a customer's statement in the preview, to print or share.
Future<void> printStatement(Party p) async =>
    previewPdf(await statementPdf(p), 'statement-${p.code ?? p.id}', title: tr('customer_statement'));

/// Every paper opens in the preview first; print or share from there.
Future<void> printPdf(Uint8List bytes, String name, {String? title}) => previewPdf(bytes, name, title: title);

Future<void> sharePdf(Uint8List bytes, String name) => Printing.sharePdf(bytes: bytes, filename: '$name.pdf');

/// The rental agreement on A4: the renter and their papers, the second
/// driver, the car, the dates and branches, the prices and allowance, the
/// extras, the deposit, the car's condition and photos when it went out,
/// and, once returned, the condition on return and the charges. Ends with
/// the terms and both signatures.
Future<Uint8List> contractPdf(Contract k) async {
  final client = k.partyId == null ? null : await Db.party(k.partyId!);
  final v = await Db.vehicle(k.vehicleId);
  final seasons = await Db.seasons();
  final c = PrintContext(client, k.date);
  String t(String key) => c.t(key);
  final (days, hours, lines) = contractCharges(k,
      kmIn: k.kmIn, fuelIn: k.fuelIn, tank: v?.tank ?? 50, seasons: seasons, t: t);
  final gross = chargesTotal(lines);
  final disc = r2(gross * k.discountPct / 100);
  final (tax, total) = app.applyTax(gross - disc);
  final terms = app.contractTerms.isEmpty ? t('default_terms') : app.contractTerms;

  pw.Widget box(String title, List<(String, String)> rows) => pw.Expanded(
        child: pw.Container(
          margin: const pw.EdgeInsets.symmetric(horizontal: 3),
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(title, style: _bold.copyWith(color: _accent)),
            pw.SizedBox(height: 4),
            for (final r in rows)
              if (r.$2.isNotEmpty) _kv(r.$1, r.$2),
          ]),
        ),
      );
  pw.Widget condition(String title, Map<String, String> m, {Map<String, String>? before}) {
    final spots = [for (final p in damagePoints.keys) if (m.containsKey(p)) p];
    final missing = [for (final i in checkItems) if (m['item_$i'] == 'missing') i];
    return pw.Container(
      width: double.infinity,
      margin: const pw.EdgeInsets.only(top: 8),
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text(title, style: _bold.copyWith(color: _accent)),
        pw.SizedBox(height: 4),
        if (spots.isEmpty) pw.Text(t('no_damage'), style: _normal),
        pw.Wrap(spacing: 6, runSpacing: 4, children: [
          for (final p in spots)
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(
                    color: before != null && before[p] != m[p] ? PdfColors.red : _line, width: before != null && before[p] != m[p] ? 1.5 : 0.8),
                borderRadius: pw.BorderRadius.circular(3),
              ),
              child: pw.Text('${t('dmg_$p')}: ${t('dmg_${m[p]}')}', style: const pw.TextStyle(fontSize: 8.5)),
            ),
        ]),
        if (missing.isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 4),
            child: pw.Text('${t('missing_items')}: ${missing.map((i) => t('chk_$i')).join('، ')}', style: _small),
          ),
      ]),
    );
  }

  List<pw.Widget> photos(String title, List<String> paths) {
    final imgs = <pw.MemoryImage>[];
    for (final p in paths.take(8)) {
      try {
        final f = File(p);
        if (f.existsSync()) imgs.add(pw.MemoryImage(f.readAsBytesSync()));
      } catch (_) {}
    }
    if (imgs.isEmpty) return [];
    return [
      pw.SizedBox(height: 8),
      pw.Text(title, style: _bold.copyWith(color: _accent)),
      pw.SizedBox(height: 4),
      pw.Wrap(spacing: 6, runSpacing: 6, children: [
        for (final i in imgs) pw.Container(width: 120, height: 90, child: pw.Image(i, fit: pw.BoxFit.cover)),
      ]),
    ];
  }

  final allowed = k.kmDay > 0 ? k.kmDay * days : 0;
  return _page(
    c,
    t(k.reserved ? 'reservation' : 'rental_agreement'),
    number: k.ticket,
    extra: [
      (t('status'), t('cs_${k.status}')),
      if (app.multiStaff && k.staffName != null) (t('agent'), k.staffName!),
    ],
    signatures: pw.Padding(
      padding: const pw.EdgeInsets.only(top: 22),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(t('renter_agrees'), style: _small),
            pw.SizedBox(height: 26),
            pw.Container(width: 190, height: 0.8, color: PdfColors.grey600),
            pw.Text(t('renter_signature'), style: _small),
          ]),
        ),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.SizedBox(height: 36),
            pw.Container(width: 190, height: 0.8, color: PdfColors.grey600),
            pw.Text(t('company_signature'), style: _small),
          ]),
        ),
        pw.Container(
          width: 100,
          height: 64,
          alignment: pw.Alignment.center,
          decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(40)),
          child: pw.Text(t('stamp'), style: _small),
        ),
      ]),
    ),
    (title) => [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        box(t('renter'), [
          if (client != null) (t('id_${client.idType ?? 'national'}'), client.idNo ?? ''),
          if (client?.idExpiry != null) (t('id_expiry'), app.date(client!.idExpiry!)),
          if (client != null) (t('nationality'), client.nationality ?? ''),
          if (client?.birthDate != null) (t('birth_date'), app.date(client!.birthDate!)),
          if (client != null) (t('licence_no'), client.licenceNo ?? ''),
          if (client?.licenceExpiry != null) (t('licence_expiry'), app.date(client!.licenceExpiry!)),
          if ((k.driver2 ?? '').isNotEmpty) (t('second_driver'), '${k.driver2}${(k.driver2Licence ?? '').isEmpty ? '' : ' (${k.driver2Licence})'}'),
        ]),
        box(t('vehicle'), [
          (t('plate'), v?.plate ?? k.plate ?? ''),
          (t('vehicle'), v?.title ?? k.vehicleTitle ?? ''),
          if (v != null) (t('car_category'), '${t('cat_${v.category}')} · ${t('gear_${v.transmission}')}'),
          if ((v?.color ?? '').isNotEmpty) (t('color'), v!.color!),
          if ((v?.vin ?? '').isNotEmpty) (t('vin'), v!.vin!),
        ]),
      ]),
      pw.SizedBox(height: 6),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        box(t('period'), [
          (t('out_at'), '${app.dateTime(k.outAt)}${(k.branchOut ?? '').isEmpty ? '' : ' · ${k.branchOut}'}'),
          (t('due_at'), '${app.dateTime(k.dueAt)}${(k.branchIn ?? '').isEmpty ? '' : ' · ${k.branchIn}'}'),
          if (k.returnedAt != null) (t('returned_at'), app.dateTime(k.returnedAt!)),
          (t('days'), '$days${hours > 0 ? ' + $hours ${t('hours')}' : ''}'),
        ]),
        box(t('km_and_fuel'), [
          if (!k.reserved) (t('km_out'), '${app.number(k.kmOut)} ${t('km')}'),
          if (k.kmIn != null) (t('km_in'), '${app.number(k.kmIn!)} ${t('km')}  (${t('driven')} ${app.number(k.driven)})'),
          (t('km_allowed'), k.kmDay > 0 ? '${app.number(allowed)} ${t('km')} · ${app.money(k.extraKm)} / ${t('km')}' : t('unlimited')),
          if (!k.reserved) (t('fuel_level'), '${k.fuelOut}/8${k.fuelIn == null ? '' : ' - ${k.fuelIn}/8'}'),
        ]),
        box(t('prices'), [
          if (k.rateDay > 0) (t('rate_day'), app.money(k.rateDay)),
          if (k.rateWeek > 0) (t('rate_week'), app.money(k.rateWeek)),
          if (k.rateMonth > 0) (t('rate_month'), app.money(k.rateMonth)),
          if (k.discountPct > 0) (t('discount'), '${app.number(k.discountPct)}%'),
          if (k.deposit > 0) (t('deposit'), '${app.money(k.deposit)} (${t(k.depositMethod)})'),
        ]),
      ]),
      pw.SizedBox(height: 10),
      pw.Container(
        color: _accent,
        child: pw.Row(children: [
          _cell(t('description'), flex: 7, style: _head),
          _cell(t('qty'), flex: 2, style: _head, num: true),
          _cell(t('unit_price'), flex: 3, style: _head, num: true),
          _cell(t('total'), flex: 3, style: _head, num: true),
        ]),
      ),
      for (var i = 0; i < lines.length; i++)
        pw.Container(
          decoration: pw.BoxDecoration(
            color: i.isOdd ? _shade : null,
            border: const pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5)),
          ),
          child: pw.Row(children: [
            _cell('${lines[i].name}${(lines[i].note ?? '').isEmpty ? '' : '\n${lines[i].note}'}', flex: 7),
            _cell(app.number(lines[i].qty), flex: 2, num: true),
            _cell(app.money(lines[i].price), flex: 3, num: true),
            _cell(app.money(lines[i].total), flex: 3, num: true),
          ]),
        ),
      pw.SizedBox(height: 8),
      pw.Row(children: [
        pw.Expanded(child: pw.Text(k.closed ? '' : t('estimate_note'), style: _small)),
        pw.SizedBox(
          width: 230,
          child: pw.Column(children: [
            if (disc > 0) _total('${t('discount')} ${app.number(k.discountPct)}%', '- ${app.money(disc)}'),
            if (tax > 0) _total(t('tax'), app.money(tax)),
            pw.SizedBox(height: 4),
            _total(t(k.closed ? 'total' : 'estimate_total'), app.money(total), strong: true),
          ]),
        ),
      ]),
      if (!k.reserved) condition(t('condition_out'), k.damageOut),
      if ((k.notesOut ?? '').isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: pw.Text(k.notesOut!, style: _normal)),
      if (k.closed) condition(t('condition_in'), k.damageIn, before: k.damageOut),
      if ((k.notesIn ?? '').isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: pw.Text(k.notesIn!, style: _normal)),
      ...photos(t('photos_out'), k.photosOut),
      ...photos(t('photos_in'), k.photosIn),
      pw.SizedBox(height: 10),
      pw.Text(t('terms'), style: _bold.copyWith(color: _accent)),
      pw.SizedBox(height: 4),
      pw.Text(terms, style: const pw.TextStyle(fontSize: 8.5)),
      pw.SizedBox(height: 6),
      pw.BarcodeWidget(barcode: pw.Barcode.code128(), data: contractCode(k.id), width: 140, height: 26, drawText: false),
    ],
  );
}

Future<void> printContract(Contract k) async => previewPdf(await contractPdf(k), 'contract-${k.ticket}',
    title: '${tr(k.reserved ? 'reservation' : 'rental_agreement')} #${k.ticket}');
