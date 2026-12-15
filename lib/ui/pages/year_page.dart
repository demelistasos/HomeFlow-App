// HomeFlow · Σελίδα «Η χρονιά» (year.js, extras.js): πίνακες όπως στο Excel, γράφημα, υπόλοιπο, ανά άτομο
import 'package:flutter/material.dart';
import '../exports.dart';

import '../../app/state.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../data/model.dart';
import '../../data/phase4.dart';
import '../forms3.dart';
import '../theme.dart';
import '../widgets.dart';

class YearPage extends StatelessWidget {
  const YearPage({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    final year = app.yearView;
    final a = db.yearAgg(year);
    double s(List<double> l) => round2(l.fold<double>(0, (x, y) => x + y));
    final totE = s(a.mExp), totI = s(a.mInc), totNoExtra = s(a.mExpNoExtra);
    final lastY = db.monthlyExpensesFor(year - 1);
    const items = [
      TabItem('exp', 'Έξοδα ανά κατηγορία', icon: '−'),
      TabItem('inc', 'Έσοδα ανά κατηγορία', icon: '+'),
      TabItem('chart', 'Γράφημα μηνών', icon: '📊'),
      TabItem('bal', 'Υπόλοιπο ανά μήνα', icon: '⚖️'),
      TabItem('people', 'Ανά πρόσωπο', icon: '👪'),
    ];
    final tab = items.any((i) => i.k == app.tabs['year']) ? app.tabs['year']! : 'exp';
    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      pageHead(context, yearNav(context, 'Η χρονιά $year', () => app.setYearView(year - 1), () => app.setYearView(year + 1)), [
        smallBtn(context, '✨ Απολογισμός έτους', () => openYearReview(context, app, year), primary: true),
        smallBtn(context, '💡 Προβλέψεις από το ${now.year - 1}', () => suggestBudgets(context, app)),
        smallBtn(context, '📊 Excel', () => exportSummary(app)),
      ]),
      Wrap(spacing: 12, children: [
        StatCard(label: 'Έσοδα $year', value: eur0(totI), color: c.inc, width: 230),
        StatCard(label: 'Έξοδα $year', value: eur0(totE), color: c.exp, width: 230, sub: lastY != null ? '${year - 1}: ${eur0(s(lastY))}' : null),
        StatCard(label: 'Διαφορά', value: eur0(totI - totE), color: totI - totE < 0 ? c.exp : c.brand, width: 230),
        StatCard(label: 'Έξοδα χωρίς έκτακτα', value: eur0(totNoExtra), width: 230, sub: 'Έκτακτα: ${eur0(totE - totNoExtra)}'),
      ]),
      HfTabs(items: items, current: tab, onSelect: (k) => app.setTab('year', k)),
      if (tab == 'exp') ...[
        _h2('Έξοδα ανά κατηγορία'),
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('Πατήστε ένα ποσό για να δείτε τις κινήσεις του.', style: TextStyle(color: c.ink3, fontSize: 14))),
        _sheet(context, db, year, a, 'expense', totE, totNoExtra, lastY),
      ],
      if (tab == 'inc') ...[_h2('Έσοδα ανά κατηγορία'), _sheet(context, db, year, a, 'income', totI, 0, null)],
      if (tab == 'chart') Panel(title: 'Έσοδα και έξοδα ανά μήνα', child: monthChartWidget(context, a.mInc, a.mExp, lastY, year)),
      if (tab == 'bal') ...[_h2('Υπόλοιπο ανά μήνα'), _balSheet(context, a)],
      if (tab == 'people') _people(context, db, year),
    ]);
  }

  Widget _h2(String t) => Padding(padding: const EdgeInsets.only(bottom: 6, left: 2), child: Text(t, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)));

  static const _catW = 200.0, _cellW = 78.0;

  Widget _wrapSheet(BuildContext context, double width, List<TableRow> rows, Map<int, TableColumnWidth> widths) {
    final c = context.hf;
    return Panel(
      padding: const EdgeInsets.all(6),
      child: Scrollbar(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: DefaultTextStyle.merge(
              style: TextStyle(fontSize: 14, color: c.ink, fontFeatures: const [FontFeature.tabularFigures()]),
              child: Table(columnWidths: widths, defaultVerticalAlignment: TableCellVerticalAlignment.middle, children: rows),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cell(String t, {bool bold = false, Color? color, bool left = false, Color? bg}) => Container(
        color: bg,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        alignment: left ? Alignment.centerLeft : Alignment.centerRight,
        child: Text(t, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: color)),
      );

  Widget _sheet(BuildContext context, Db db, int year, YearAgg a, String type, double grand, double totNoExtra, List<double>? lastY) {
    final c = context.hf;
    final isExp = type == 'expense';
    final data = a.byCat[isExp ? 'exp' : 'inc']!, pl = a.byCat[isExp ? 'expPl' : 'incPl']!;
    final cats = stableSorted(db.categories.where((x) => x['type'] == type && (x['archived'] != true || data[x['id']] != null)), (x, y) => numOf(x['order']).compareTo(numOf(y['order'])));
    final monthTot = isExp ? a.mExp : a.mInc;
    final head = [
      _cell(isExp ? 'Έξοδα' : 'Έσοδα', bold: true, left: true),
      for (final m in monthsShort) _cell(m, bold: true),
      _cell('Σύνολο', bold: true),
      _cell('%', bold: true),
      if (isExp) ...[_cell('${year - 1}', bold: true), _cell('Πρόβλεψη', bold: true), _cell('Υπόλοιπο', bold: true)],
    ];
    final rows = <TableRow>[TableRow(decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line2, width: 2))), children: head)];
    for (final cat in cats) {
      final id = strOf(cat['id']);
      final arr = data[id] ?? List.filled(12, 0.0), parr = pl[id] ?? List.filled(12, 0.0);
      final tot = round2(arr.fold<double>(0, (x, y) => x + y));
      final prev = isExp ? db.categoryYearTotal(id, year - 1) : null;
      final budget = numOf(cat['budget']);
      final rem = isExp && budget != 0 ? round2(budget - tot) : null;
      rows.add(TableRow(decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))), children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '${cat['icon']} ${cat['name']}'),
            if (truthy(cat['extra'])) TextSpan(text: '  έκτακτο', style: TextStyle(fontSize: 12, color: c.warn, fontWeight: FontWeight.w700)),
          ]), maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
        for (var m = 0; m < 12; m++)
          InkWell(
            onTap: () => app.openList(year: year, month: m + 1, cat: id, type: type),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(arr[m] != 0 ? numFmt(arr[m]) : '·', style: TextStyle(color: arr[m] != 0 ? null : c.ink3)),
                if (parr[m] != 0) Text('+${numFmt(parr[m])}', style: TextStyle(fontSize: 11, color: c.ink3)),
              ]),
            ),
          ),
        _cell(numFmt(tot), bold: true),
        _cell(grand != 0 ? '${jsRound(tot / grand * 100)}%' : '', color: c.ink3),
        if (isExp) ...[
          _cell(prev != null ? numFmt(prev) : '', color: c.ink3),
          _cell(budget != 0 ? numFmt(budget) : ''),
          _cell(rem == null ? '' : numFmt(rem), color: rem == null ? null : rem < 0 ? c.exp : c.inc, bold: rem != null),
        ],
      ]));
    }
    final prevTot = isExp && lastY != null ? round2(lastY.fold<double>(0, (x, y) => x + y)) : null;
    final budTot = isExp ? round2(cats.fold<double>(0, (x, cat) => x + numOf(cat['budget']))) : 0.0;
    rows.add(TableRow(decoration: BoxDecoration(color: c.soft, border: Border(top: BorderSide(color: c.line2, width: 2))), children: [
      _cell('Σύνολο ${isExp ? 'εξόδων' : 'εσόδων'}', bold: true, left: true),
      for (final v in monthTot) _cell(numFmt(v), bold: true),
      _cell(numFmt(grand), bold: true),
      _cell(''),
      if (isExp) ...[_cell(prevTot != null ? numFmt(prevTot) : '', bold: true), _cell(budTot != 0 ? numFmt(budTot) : '', bold: true), _cell(budTot != 0 ? numFmt(budTot - grand) : '', bold: true, color: budTot != 0 && budTot - grand < 0 ? c.exp : null)],
    ]));
    if (isExp) {
      rows.add(TableRow(children: [
        _cell('Χωρίς τα έκτακτα', left: true, color: c.ink3),
        for (final v in a.mExpNoExtra) _cell(numFmt(v), color: c.ink3),
        _cell(numFmt(totNoExtra), color: c.ink3),
        _cell(''), _cell(''), _cell(''), _cell(''),
      ]));
    }
    final cols = 1 + 12 + 2 + (isExp ? 3 : 0);
    return _wrapSheet(context, _catW + (cols - 1) * _cellW, rows, {0: const FixedColumnWidth(_catW), for (var i = 1; i < cols; i++) i: const FixedColumnWidth(_cellW)});
  }

  Widget _balSheet(BuildContext context, YearAgg a) {
    final c = context.hf;
    var cum = 0.0;
    final balRow = [for (var m = 0; m < 12; m++) cum += a.mInc[m] - a.mExp[m]];
    final rows = [
      TableRow(decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line2, width: 2))), children: [_cell('Υπόλοιπο', bold: true, left: true), for (final m in monthsShort) _cell(m, bold: true)]),
      TableRow(decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))), children: [
        _cell('Διαφορά μήνα', left: true),
        for (var m = 0; m < 12; m++) () { final d = a.mInc[m] - a.mExp[m]; return _cell(numFmt(d), color: d < 0 ? c.exp : c.inc); }(),
      ]),
      TableRow(decoration: BoxDecoration(color: c.soft), children: [
        _cell('Από αρχή χρονιάς', bold: true, left: true),
        for (final v in balRow) _cell(numFmt(v), bold: true, color: v < 0 ? c.exp : null),
      ]),
    ];
    return _wrapSheet(context, _catW + 12 * _cellW, rows, {0: const FixedColumnWidth(_catW), for (var i = 1; i <= 12; i++) i: const FixedColumnWidth(_cellW)});
  }

  Widget _people(BuildContext context, Db db, int year) {
    final c = context.hf;
    final rows = db.personYearRows(year);
    if (rows.isEmpty) return Panel(child: EmptyNote('Δεν υπάρχουν κινήσεις για το $year.'));
    return Panel(
      title: '👪 Ανά πρόσωπο $year',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Από το πεδίο «Πρόσωπο» κάθε κίνησης. Όσες δεν έχουν πρόσωπο εμφανίζονται ως «Κοινά».', style: TextStyle(color: c.ink3, fontSize: 14)),
        const SizedBox(height: 8),
        HfTable(
          headers: const ['Πρόσωπο', 'Έσοδα', 'Έξοδα', 'Διαφορά', 'Κύρια κατηγορία εξόδων'],
          right: const {1, 2, 3},
          minWidth: 760,
          rows: [
            for (final r in rows)
              [
                Text(r.who.isNotEmpty ? r.who : 'Κοινά (χωρίς πρόσωπο)', style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(eur(r.inc), style: TextStyle(color: c.inc)),
                Text(eur(r.exp), style: TextStyle(color: c.exp)),
                Text('${r.inc - r.exp < 0 ? '−' : ''}${eur((r.inc - r.exp).abs())}', style: TextStyle(color: r.inc - r.exp < 0 ? c.exp : c.inc, fontWeight: FontWeight.w700)),
                Text(r.top.map((e) => '${db.catName(e.key)} ${eur0(e.value)}').join(' · '), style: TextStyle(color: c.ink3)),
              ],
          ],
        ),
      ]),
    );
  }
}
