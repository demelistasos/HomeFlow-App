// HomeFlow · Σελίδα «Κινήσεις» (list.js, tables.js)
import 'package:flutter/material.dart';

import '../bank_dialog.dart';
import '../excel_dialog.dart';
import '../exports.dart';

import '../../app/state.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../data/model.dart';
import '../../data/tx.dart';
import '../theme.dart';
import '../widgets.dart';
import 'home_page.dart' show TxRow;

class ListPage extends StatefulWidget {
  const ListPage({super.key, required this.app});
  final AppState app;
  @override
  State<ListPage> createState() => _ListPageState();
}

class _ListPageState extends State<ListPage> {
  AppState get app => widget.app;
  ListFilter get f => app.listFilter;
  late final qCtl = TextEditingController(text: f.q);
  int sortCol = -1, sortDir = 0; // στήλη πίνακα: 0 ημερομηνία, 1 κατηγορία, 5 ποσό

  @override
  void dispose() { qCtl.dispose(); super.dispose(); }

  void _set(VoidCallback fn) { fn(); app.refresh(); }

  /// Ημερομηνία για πίνακα: «Πέμ 1/10» (το έτος μόνο αν είναι άλλο από το φίλτρο)
  String tableDate(J t) {
    if (t['dayKnown'] == false) return months[mOf(t) - 1];
    final d = parseDay(strOf(t['date']));
    return '${weekdays[jsWeekday(d)].substring(0, 3)} ${d.day}/${d.month}${yOf(t) != f.year ? '/${'${yOf(t)}'.substring(2)}' : ''}';
  }


  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    if (qCtl.text != f.q) qCtl.text = f.q;
    final years = {...db.yearsWithTx(), now.year}.toList()..sort((a, b) => b - a);
    final rows = db.filteredList(f);
    final real = rows.where((t) => t['planned'] != true);
    final tE = db.sum(real.where((t) => t['type'] == 'expense')), tI = db.sum(real.where((t) => t['type'] == 'income'));
    final cats = db.categories.where((x) => f.type == 'all' || x['type'] == f.type).toList()
      ..sort((a, b) { final t = strOf(a['type']).compareTo(strOf(b['type'])); return t != 0 ? t : strOf(a['name']).compareTo(strOf(b['name'])); });
    if (f.cat.isNotEmpty && !cats.any((x) => x['id'] == f.cat)) f.cat = '';
    var sorted = rows;
    if (sortCol >= 0 && sortDir != 0) {
      int cmp(J a, J b) => switch (sortCol) {
            1 => db.catName(a['categoryId']).compareTo(db.catName(b['categoryId'])),
            5 => (a['type'] == 'income' ? 1 : -1) * numOf(a['amount']).compareTo((b['type'] == 'income' ? 1 : -1) * numOf(b['amount'])),
            _ => strOf(a['date']).compareTo(strOf(b['date'])),
          };
      sorted = [...rows]..sort((a, b) => cmp(a, b) * sortDir);
    }
    final ym = '${f.year != 0 ? f.year : 'όλα'}${f.month != 0 ? '-${pad(f.month)}' : ''}';

    Widget dd<T>(T value, List<(T, String)> items, ValueChanged<T> on, String tip, {bool fill = false}) => Tooltip(
          message: tip,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: c.btn, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line2)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(value: value, isExpanded: fill, items: [for (final (v, l) in items) DropdownMenuItem(value: v, child: Text(l))], onChanged: (v) { if (v != null) on(v); }),
            ),
          ),
        );

    final narrow = MediaQuery.sizeOf(context).width < 600;
    final prevM = IconButton(tooltip: 'Προηγούμενος μήνας', onPressed: () => _set(() {
      if (f.year == 0) f.year = now.year;
      if (f.month == 0) { f.month = 12; f.year--; } else if (f.month == 1) { f.month = 12; f.year--; } else { f.month--; }
    }), icon: const Icon(Icons.chevron_left_rounded));
    final nextM = IconButton(tooltip: 'Επόμενος μήνας', onPressed: () => _set(() {
      if (f.year == 0) f.year = now.year;
      if (f.month == 0 || f.month == 12) { f.month = 1; f.year++; } else { f.month++; }
    }), icon: const Icon(Icons.chevron_right_rounded));
    final yearDd = dd<int>(f.year, [for (final y in years) (y, '$y'), (0, 'Όλες οι χρονιές')], (v) => _set(() => f.year = v), 'Χρονιά');
    final monthDd = dd<int>(f.month, [(0, 'Όλοι οι μήνες'), for (var i = 1; i <= 12; i++) (i, months[i - 1])], (v) => _set(() => f.month = v), 'Μήνας', fill: narrow);

    final top = [
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
        const Text('Κινήσεις', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          smallBtn(context, '⬇ Από PDF τράπεζας', () => importBankPdf(context, app), primary: true),
          smallBtn(context, '⬇ Από Excel', () => importExcel(context, app)),
          smallBtn(context, '📄 Μόνο αυτές οι κινήσεις', () => exportTx(app, rows, 'Κινήσεις ${f.month != 0 ? '${months[f.month - 1]} ' : ''}${f.year != 0 ? f.year : ''}', 'NIKOnomy-κινήσεις-$ym.xlsx')),
          smallBtn(context, '📊 Excel', () => exportSummary(app)),
        ]),
      ]),
      const SizedBox(height: 12),
      HfTabs(
        items: const [TabItem('all', 'Όλες', icon: '📋'), TabItem('expense', 'Έξοδα', icon: '−'), TabItem('income', 'Έσοδα', icon: '+')],
        current: f.type,
        onSelect: (k) => _set(() { f.type = k; f.cat = ''; app.tabs['list'] = k; }),
      ),
      // στο κινητό: ‹ μήνας › μαζί σε μία γραμμή, και η χρονιά από κάτω
      if (narrow) Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(children: [prevM, const SizedBox(width: 8), Expanded(child: monthDd), const SizedBox(width: 8), nextM])),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (narrow) yearDd else ...[prevM, yearDd, monthDd, nextM],
        smallBtn(context, 'Σήμερα', () => _set(() { f.year = now.year; f.month = now.month; })),
        dd<String>(f.cat, [('', 'Όλες οι κατηγορίες'), for (final x in cats) (strOf(x['id']), '${x['icon']} ${x['name']}')], (v) => _set(() => f.cat = v), 'Κατηγορία'),
        SizedBox(
          width: 260,
          child: TextField(
            controller: qCtl,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: 'Αναζήτηση (π.χ. λαϊκή, 50)', isDense: true,
                suffixIcon: qCtl.text.isEmpty ? null : IconButton(tooltip: 'Καθαρισμός', icon: const Icon(Icons.close_rounded), onPressed: () => _set(() { qCtl.clear(); f.q = ''; }))),
            onChanged: (v) => _set(() => f.q = v),
          ),
        ),
        if (f.any) TextButton(onPressed: () => _set(() { f.clear(); qCtl.clear(); app.tabs['list'] = 'all'; }), child: const Text('✕ Καθαρισμός φίλτρων')),
      ]),
      const SizedBox(height: 14),
      Wrap(spacing: 12, runSpacing: 12, children: [
        _card(context, 'Έσοδα', eur(tI), c.inc),
        _card(context, 'Έξοδα', eur(tE), c.exp),
        _card(context, 'Κινήσεις που βρέθηκαν', int0(rows.length), c.ink),
      ]),
      const SizedBox(height: 14),
      if (rows.isEmpty) const Panel(child: EmptyNote('Δεν βρέθηκαν κινήσεις με αυτά τα φίλτρα.')),
    ];
    // οι γραμμές φτιάχνονται καθώς κυλάει η σελίδα: όλες μαζί, με χιλιάδες κινήσεις, καθυστερούσαν
    return CustomScrollView(slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        sliver: SliverToBoxAdapter(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: top)),
      ),
      if (rows.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverLayoutBuilder(builder: (ctx, sc) {
            final wide = sc.crossAxisExtent >= 820;
            return PanelSliver(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: wide ? 6 : 8),
              sliver: wide
                  ? SliverList.builder(itemCount: sorted.length + 1, itemBuilder: (_, i) => i == 0 ? _head(context) : _row(context, db, sorted[i - 1]))
                  : SliverList.builder(itemCount: sorted.length, itemBuilder: (_, i) => TxRow(db: db, t: sorted[i], onTap: () => app.hooks?.openTx('', id: strOf(sorted[i]['id'])))),
            );
          }),
        ),
      const SliverToBoxAdapter(child: SizedBox(height: 100)),
    ]);
  }

  Widget _card(BuildContext context, String label, String value, Color col) => SizedBox(
        width: 240,
        child: Panel(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: context.hf.ink2, fontWeight: FontWeight.w600)),
            Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: col)),
          ]),
        ),
      );

  /// Οι στήλες του πίνακα: σταθερό πλάτος στην ημερομηνία και στο ποσό, τα υπόλοιπα μοιράζονται τον χώρο
  Widget _cols(List<Widget> w) => Row(children: [
        SizedBox(width: 110, child: w[0]),
        Expanded(flex: 22, child: w[1]),
        Expanded(flex: 30, child: w[2]),
        Expanded(flex: 14, child: w[3]),
        Expanded(flex: 18, child: w[4]),
        SizedBox(width: 140, child: w[5]),
      ]);

  Widget _head(BuildContext context) {
    final c = context.hf;
    Widget th(String label, int col, {bool right = false}) {
      final sortable = col == 0 || col == 1 || col == 5;
      final arrow = sortCol == col && sortDir != 0 ? (sortDir == 1 ? ' ▲' : ' ▼') : '';
      final text = Text('$label$arrow', textAlign: right ? TextAlign.right : TextAlign.left, style: TextStyle(fontWeight: FontWeight.w800, color: c.ink2));
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: sortable
            ? InkWell(
                onTap: () => setState(() {
                  if (sortCol != col) { sortCol = col; sortDir = 1; } else { sortDir = sortDir == 1 ? -1 : sortDir == -1 ? 0 : 1; }
                  if (sortDir == 0) sortCol = -1;
                }),
                child: Tooltip(message: 'Πατήστε για ταξινόμηση', child: text),
              )
            : text,
      );
    }

    return _cols([th('Ημερομηνία', 0), th('Κατηγορία', 1), th('Σημείωση', 2), th('Πρόσωπο', 3), th('Τρόπος', 4), th('Ποσό', 5, right: true)]);
  }

  Widget _row(BuildContext context, Db db, J t) {
    final c = context.hf;
    Widget td(Widget w, {bool right = false}) => Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9), child: Align(alignment: right ? Alignment.centerRight : Alignment.centerLeft, child: w));
    final income = t['type'] == 'income';
    final tn = truthy(t['tenantId']) ? db.tenantById(t['tenantId']) : null;
    final acc = db.accById(strOf(t['accountId']));
    final cells = [
      td(Text(tableDate(t))),
      td(Text('${db.catIcon(t['categoryId'])} ${db.catName(t['categoryId'])}', maxLines: 1, overflow: TextOverflow.ellipsis)),
      td(Text.rich(TextSpan(children: [
        TextSpan(text: strOf(t['note'])),
        if (db.refundText(t).isNotEmpty) TextSpan(text: '${truthy(t['note']) ? ' · ' : ''}${db.refundText(t)}', style: TextStyle(color: c.ink3)),
        if (t['planned'] == true) TextSpan(text: '  προγραμματισμένο', style: TextStyle(fontSize: 12, color: c.brand, fontWeight: FontWeight.w700)),
      ]), maxLines: 2, overflow: TextOverflow.ellipsis)),
      td(GText(tn != null ? '🔑 ${tn['name']}' : strOf(t['person']), maxLines: 1, overflow: TextOverflow.ellipsis)),
      td(Text([strOf(t['method']), db.accLabel(acc)].where((x) => x.isNotEmpty).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis)),
      td(Text('${income ? '+' : '−'} ${eur(numOf(t['amount']))}', style: TextStyle(fontWeight: FontWeight.w800, color: income ? c.inc : c.exp, fontFeatures: const [FontFeature.tabularFigures()])), right: true),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
      child: InkWell(onTap: () => app.hooks?.openTx('', id: strOf(t['id'])), child: _cols(cells)),
    );
  }
}
