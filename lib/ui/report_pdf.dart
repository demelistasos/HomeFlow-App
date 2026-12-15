// HomeFlow · Σύνοψη μήνα σε PDF (μία σελίδα Α4, για αρχείο ή για τον λογιστή)
// Ίδιο περιεχόμενο και ίδια διάταξη με το report.js του παλιού HomeFlow. Οι αριθμοί έρχονται από
// το monthReport (data/phase5.dart), που ελέγχεται απέναντι στο παλιό.
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/format.dart';
import '../data/db.dart';
import '../data/phase5.dart';
import '../data/tx.dart';

const _ink = PdfColor.fromInt(0xFF10242B), _ink2 = PdfColor.fromInt(0xFF4A6470), _ink3 = PdfColor.fromInt(0xFF6B8790);
const _brand = PdfColor.fromInt(0xFF0E7C86), _inc = PdfColor.fromInt(0xFF1D7F4E), _exp = PdfColor.fromInt(0xFFC2412D);
const _line = PdfColor.fromInt(0xFFD5E2E6), _line2 = PdfColor.fromInt(0xFF9FB8BF), _row = PdfColor.fromInt(0xFFE6EEF0), _soft = PdfColor.fromInt(0xFFF7FAFB);

class _Fonts {
  _Fonts(this.r, this.m, this.b);
  final pw.Font r, m, b;
}

_Fonts? _fonts;
Future<_Fonts> _loadFonts() async {
  if (_fonts != null) return _fonts!;
  Future<pw.Font> f(String n) async => pw.Font.ttf(await rootBundle.load('assets/fonts/pdf/$n'));
  return _fonts = _Fonts(await f('roboto-regular.ttf'), await f('roboto-medium.ttf'), await f('roboto-bold.ttf'));
}

/// Κόβει το κείμενο ώστε να χωράει σε μία γραμμή (με «…»), περίπου όπως το text-overflow του παλιού
String _fit(String s, double widthPt, double size) {
  final max = (widthPt / (size * 0.5)).floor();
  return s.length <= max || max < 2 ? s : '${s.substring(0, max - 1)}…';
}

Future<Uint8List> monthReportPdf(Db db, MonthReport r) async {
  final f = await _loadFonts();
  final dense = r.layout.dense;
  final fs = dense ? 8.6 : 9.6, small = dense ? 7.4 : 8.0, pad = dense ? 1.6 : 2.2;
  const mm = PdfPageFormat.mm;
  final page = PdfPageFormat.a4.copyWith(marginTop: 12 * mm, marginLeft: 13 * mm, marginRight: 13 * mm, marginBottom: 11 * mm);
  final contentW = page.availableWidth;
  final today = shortDate(todayStr());
  final monthName = months[r.m - 1];

  pw.TextStyle st({double? size, pw.Font? font, PdfColor color = _ink}) => pw.TextStyle(font: font ?? f.r, fontSize: size ?? fs, color: color);
  pw.Widget cell(String text, double w, {bool right = false, PdfColor color = _ink, pw.Font? font, bool italic = false, String? note}) {
    final t = _fit(text, w - 8, fs);
    return pw.Padding(
      padding: pw.EdgeInsets.symmetric(horizontal: 4, vertical: pad),
      child: note == null
          ? pw.Text(t, maxLines: 1, textAlign: right ? pw.TextAlign.right : pw.TextAlign.left, style: st(font: font, color: italic ? _ink3 : color))
          : pw.RichText(maxLines: 1, text: pw.TextSpan(children: [pw.TextSpan(text: t, style: st(font: font, color: color)), pw.TextSpan(text: ' $note', style: st(size: small, color: _ink3))])),
    );
  }

  pw.Widget head(String text, double w, {bool right = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: pw.Text(_fit(text, w - 8, small), maxLines: 1, textAlign: right ? pw.TextAlign.right : pw.TextAlign.left, style: st(size: dense ? 7.6 : 8.0, font: f.m, color: _ink2)),
      );
  const rowLine = pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _row, width: .75)));
  const headLine = pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line2, width: 1.1)));
  const footLine = pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line2, width: 1.1)));

  pw.Widget table(List<double> widths, List<pw.Widget> header, List<List<pw.Widget>> rows, List<pw.Widget>? foot) => pw.Table(
        columnWidths: {for (var i = 0; i < widths.length; i++) i: pw.FixedColumnWidth(widths[i])},
        children: [
          if (header.isNotEmpty) pw.TableRow(decoration: headLine, children: header),
          for (final r in rows) pw.TableRow(decoration: rowLine, children: r),
          if (foot != null) pw.TableRow(decoration: footLine, children: foot),
        ],
      );
  pw.Widget h2(String t) => pw.Padding(
        padding: pw.EdgeInsets.only(top: dense ? 9 : 11, bottom: dense ? 2 : 3),
        child: pw.Text(t, style: st(size: dense ? 10 : 10.5, font: f.b, color: _brand)),
      );

  // ---- έσοδα και έξοδα ανά κατηγορία (δύο στήλες) ----
  final colW = (contentW - 14) / 2, amtW = 7.4 * fs, pcW = 3.9 * fs;
  pw.Widget catTable(List<RptCat> all, String type) {
    final cut = rptCut(all, r.layout.cats);
    final rows = cut.rest.isNotEmpty ? [...cut.shown, RptCat('Άλλες ${cut.rest.length} κατηγορίες', false, round2(cut.rest.fold<double>(0, (a, x) => a + x.v)), more: true)] : cut.shown;
    final total = round2(all.fold<double>(0, (a, x) => a + x.v));
    final nameW = colW - amtW - pcW;
    return table(
      [nameW, amtW, pcW],
      [head(type == 'expense' ? 'Έξοδα ανά κατηγορία' : 'Έσοδα ανά κατηγορία', nameW), head('Ποσό', amtW, right: true), head('%', pcW, right: true)],
      rows.isEmpty
          ? [[cell('Δεν υπάρχουν ${type == 'expense' ? 'έξοδα' : 'έσοδα'}.', nameW, italic: true), pw.SizedBox(), pw.SizedBox()]]
          : [
              for (final x in rows)
                [
                  cell(x.name, nameW, italic: x.more, note: x.extra ? '(έκτακτο)' : null),
                  cell(eur(x.v), amtW, right: true),
                  cell(total != 0 ? '${jsRound(x.v / total * 100)}%' : '', pcW, right: true, color: _ink3),
                ],
            ],
      [cell('Σύνολο', nameW, font: f.b), cell(eur(total), amtW, right: true, font: f.b), pw.SizedBox()],
    );
  }

  // ---- ενοίκια του μήνα ----
  pw.Widget? rentTable() {
    final rows = r.rent;
    if (rows.isEmpty) return null;
    final sorted = [...rows]..sort((a, b) {
        final c = (b.bad ? 1 : 0) - (a.bad ? 1 : 0);
        return c != 0 ? c : b.bal.compareTo(a.bal);
      });
    final cut = rows.length > r.layout.rent ? rptCut(sorted, r.layout.rent) : (shown: rows, rest: <RptRent>[]);
    double s(double Function(RptRent) g) => round2(rows.fold<double>(0, (a, x) => a + g(x)));
    final due = s((x) => x.st.due), paid = s((x) => x.st.paid), owed = s((x) => x.bal > 0 ? x.bal : 0);
    final restOwed = round2(cut.rest.fold<double>(0, (a, x) => a + (x.bal > 0 ? x.bal : 0)));
    final tenW = contentW * .30, stW = 7.6 * fs, propW = contentW - tenW - 3 * amtW - stW;
    final w = [tenW, propW, amtW, amtW, stW, amtW];
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      h2('Ενοίκια ${monthsGen[r.m - 1]}'),
      table(
        w,
        [head('Ενοικιαστής', tenW), head('Ακίνητο', propW), head('Ενοίκιο', amtW, right: true), head('Πληρωμή', amtW, right: true), head('Κατάσταση', stW), head('Σύν. οφειλή', amtW, right: true)],
        [
          for (final x in cut.shown)
            [
              cell(strOf(x.t['name']), tenW, note: db.shareOf(x.t) != 100 ? '(${jsNum(db.shareOf(x.t))}% μερίδιό μας)' : null),
              cell(strOf(x.t['property']), propW),
              cell(eur(x.st.due), amtW, right: true),
              cell(eur(x.st.paid), amtW, right: true),
              cell(x.state, stW, color: x.bad ? _exp : _inc, font: x.bad ? f.m : null),
              cell(x.bal > 0.005 ? eur(x.bal) : '—', amtW, right: true, color: x.bal > 0.005 ? _exp : _ink, font: x.bal > 0.005 ? f.m : null),
            ],
          if (cut.rest.isNotEmpty)
            [
              cell('και άλλοι ${cut.rest.length} ${cut.rest.length == 1 ? 'ενοικιαστής' : 'ενοικιαστές'}', tenW, italic: true),
              pw.SizedBox(), pw.SizedBox(), pw.SizedBox(), pw.SizedBox(),
              cell(restOwed != 0 ? eur(restOwed) : '—', amtW, right: true, italic: true),
            ],
        ],
        [cell('Σύνολο', tenW, font: f.b), pw.SizedBox(), cell(eur(due), amtW, right: true, font: f.b), cell(eur(paid), amtW, right: true, font: f.b), pw.SizedBox(),
          cell(owed != 0 ? eur(owed) : '—', amtW, right: true, font: f.b)],
      ),
    ]);
  }

  // ---- εκκρεμότητες ----
  pw.Widget todoTable() {
    if (r.todo.isEmpty) {
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [h2('Εκκρεμότητες'), pw.Text('Καμία εκκρεμότητα.', style: st(color: _ink3))]);
    }
    final cut = rptCut(r.todo, r.layout.todo);
    final restAmt = round2(cut.rest.fold<double>(0, (a, x) => a + x.amt));
    final whenW = 10.5 * fs, textW = contentW - whenW - amtW;
    pw.Widget dot(bool late) => pw.Container(
          width: 5, height: 5, margin: const pw.EdgeInsets.only(right: 4, top: 1),
          decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, color: late ? _exp : null, border: late ? null : pw.Border.all(color: _ink3, width: .8)),
        );
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      h2('Εκκρεμότητες'),
      table([textW, whenW, amtW], const [], [
        for (final x in cut.shown)
          [
            pw.Padding(
              padding: pw.EdgeInsets.symmetric(horizontal: 4, vertical: pad),
              child: pw.Row(children: [dot(x.late), pw.Expanded(child: pw.Text(_fit(x.text, textW - 18, fs), maxLines: 1, style: st()))]),
            ),
            cell(x.when, whenW, color: x.late ? _exp : _ink2, font: x.late ? f.m : null),
            cell(x.amt != 0 ? eur(x.amt) : '', amtW, right: true),
          ],
        if (cut.rest.isNotEmpty) [cell('και άλλες ${cut.rest.length} εκκρεμότητες', textW, italic: true), pw.SizedBox(), cell(restAmt != 0 ? eur(restAmt) : '', amtW, right: true, italic: true)],
      ], null),
    ]);
  }

  pw.Widget total(String label, double v, PdfColor color, String sub) => pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.fromLTRB(10, 5, 10, 6),
          decoration: pw.BoxDecoration(color: _soft, border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(7)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(label.toUpperCase(), style: st(size: 8, font: f.m, color: _ink2)),
            pw.Text(v < 0 ? '−${eur(-v)}' : eur(v), style: st(size: 15, font: f.b, color: color)),
            pw.Text(_fit(sub, (contentW - 16) / 3 - 20, 7.8), maxLines: 1, style: st(size: 7.8, color: _ink2)),
          ]),
        ),
      );

  final doc = pw.Document(version: PdfVersion.pdf_1_4, title: 'HomeFlow $monthName ${r.y}', author: 'HomeFlow', creator: 'HomeFlow');
  final rent = rentTable();
  doc.addPage(pw.Page(
    pageFormat: page,
    build: (ctx) => pw.Stack(children: [
      pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 5),
          margin: const pw.EdgeInsets.only(bottom: 9),
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _brand, width: 1.9))),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.RichText(text: pw.TextSpan(children: [
              pw.TextSpan(text: '$monthName ', style: st(size: 20, font: f.b)),
              pw.TextSpan(text: '${r.y}', style: st(size: 20, font: f.m, color: _ink3)),
            ])),
            pw.Spacer(),
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('HomeFlow', style: st(size: 10.5, font: f.b, color: _brand)),
              pw.Text('Σύνοψη μήνα', style: st(size: 8.5, color: _ink2)),
            ]),
          ]),
        ),
        pw.Row(children: [
          total('Έσοδα', r.tI, _inc, 'από αρχή χρονιάς ${eur(r.yI)}'),
          pw.SizedBox(width: 8),
          total('Έξοδα', r.tE, _exp, '${r.extra != 0 ? 'έκτακτα ${eur(r.extra)} · ' : ''}από αρχή χρονιάς ${eur(r.yE)}'),
          pw.SizedBox(width: 8),
          total('Υπόλοιπο', r.bal, r.bal < 0 ? _exp : _inc, 'από αρχή χρονιάς ${eur(round2(r.yI - r.yE))}'),
        ]),
        pw.SizedBox(height: 9),
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(width: colW, child: catTable(r.cI, 'income')),
          pw.SizedBox(width: 14),
          pw.SizedBox(width: colW, child: catTable(r.cE, 'expense')),
        ]),
        ?rent,
        todoTable(),
      ]),
      pw.Positioned(
        left: 0, right: 0, bottom: 0,
        child: pw.Container(
          padding: const pw.EdgeInsets.only(top: 3),
          decoration: const pw.BoxDecoration(color: PdfColors.white, border: pw.Border(top: pw.BorderSide(color: _line, width: .75))),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Expanded(child: pw.Text('Τα προγραμματισμένα που δεν έχουν πραγματοποιηθεί δεν υπολογίζονται στα σύνολα. Εκκρεμότητες όπως ήταν στις $today.', style: st(size: 7.5, color: _ink3))),
            pw.SizedBox(width: 12),
            pw.Text('HomeFlow · $today', style: st(size: 7.5, color: _ink3)),
          ]),
        ),
      ),
    ]),
  ));
  return doc.save();
}
