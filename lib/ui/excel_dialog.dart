// NIKOnomy · «Από Excel»: διαλέγετε το αρχείο, βλέπετε τι λείπει από την εφαρμογή, και μετά «Πέρασμα».
import 'dart:isolate';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app/errors.dart';
import '../app/state.dart';
import '../core/format.dart';
import '../data/db.dart';
import '../data/excel_import.dart';
import '../data/excel_read.dart';
import '../data/excel_table.dart';
import '../data/tx.dart';
import 'bank_dialog.dart';
import 'forms.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> importExcel(BuildContext context, AppState app) async {
  try {
    final f = await FilePicker.pickFile(dialogTitle: 'Διαλέξτε το αρχείο Excel', type: FileType.custom, allowedExtensions: ['xls', 'xlsx']);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    List<XlTable>? tables;
    String? password;
    while (tables == null) {
      try {
        final p = password;
        tables = await Isolate.run(() => findTables(readExcel(bytes, password: p)));
      } on ExcelError catch (e) {
        if (!e.password || !context.mounted) rethrow;
        password = await askFilePassword(context, e.message, 'Γράψτε τον κωδικό του αρχείου. Δεν αποθηκεύεται.');
        if (password == null) return;
      }
    }
    if (tables.isEmpty) throw const ExcelError('Δεν βρέθηκε κανένα ποσό σε αυτό το αρχείο.');
    if (context.mounted) await showExcelImport(context, app, tables);
  } catch (e, s) {
    if (e is! ExcelError) logError(e, s);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => AlertDialog(
        title: const Text('Το Excel δεν πέρασε'),
        content: Text(e is ExcelError ? e.message : 'Κάτι πήγε στραβά και το αρχείο δεν διαβάστηκε. Δεν πέρασε τίποτα.'),
        actions: [FilledButton(autofocus: true, onPressed: () => Navigator.pop(ctx), child: const Text('Εντάξει'))],
      ),
    );
  }
}

Future<void> showExcelImport(BuildContext context, AppState app, List<XlTable> tables) => showHfDialog<void>(context, (_) => ExcelImportView(app: app, tables: tables), maxWidth: 820);

class ExcelImportView extends StatefulWidget {
  const ExcelImportView({super.key, required this.app, required this.tables});
  final AppState app;
  final List<XlTable> tables;
  @override
  State<ExcelImportView> createState() => _ExcelImportViewState();
}

class _ExcelImportViewState extends State<ExcelImportView> {
  AppState get app => widget.app;
  Db get db => app.db!;
  late ExcelImport imp = ExcelImport(db, widget.tables.first);
  XlLine? _shown;
  late bool _columns = widget.tables.first.rows.isEmpty;
  bool _touched = false;

  void _do(VoidCallback fn) => setState(() { fn(); _touched = true; });

  Future<void> _apply() async {
    final open = imp.open.length;
    if (open > 0 && !await confirmBox(context, open == 1 ? 'Μένει 1 γραμμή χωρίς κατηγορία' : 'Μένουν $open γραμμές χωρίς κατηγορία', body: 'Αυτές δεν θα περάσουν τώρα. Όποτε θέλετε, ανοίξτε ξανά το ίδιο αρχείο: όσα πέρασαν δεν θα μπουν δύο φορές.', ok: 'Πέρασμα των υπολοίπων')) return;
    if (!mounted) return;
    final r = imp.apply();
    app.changed();
    Navigator.pop(context);
    app.toast(r.count == 1 ? 'Πέρασε 1 ποσό από το Excel.' : 'Πέρασαν ${r.count} ποσά από το Excel.', undo: () { r.undo(); app.changed(); });
  }

  Future<void> _close() async {
    if (_touched && !await confirmBox(context, 'Να κλείσει χωρίς πέρασμα;', body: 'Οι επιλογές που κάνατε δεν θα κρατηθούν.', ok: 'Κλείσιμο')) return;
    if (mounted) Navigator.pop(context);
  }

  void _use(XlTable t) => setState(() { imp = ExcelImport(db, t); _shown = null; _touched = false; });
  void _spec(XlSpec x) => _use(readList(imp.table.sheet, x));

  Future<void> _pickTable() async {
    final i = await showHfDialog<int>(context, (ctx) => PickerBox(
      title: 'Από ποιο φύλλο;',
      children: [
        for (final (k, x) in widget.tables.indexed)
          RowItem(
            icon: '📄', title: Text(x.sheet.name),
            sub: [x.spec == null ? 'πίνακας με μήνες' : 'λίστα', x.rows.take(3).map((r) => r.label).where((l) => l.isNotEmpty).join(', ')].where((s) => s.isNotEmpty).join(' · '),
            onTap: () => Navigator.pop(ctx, k),
          ),
      ],
    ), maxWidth: 560);
    if (i != null && mounted) { _use(widget.tables[i]); _columns = imp.table.rows.isEmpty; }
  }

  Future<void> _pick(XlLine l) async {
    final id = await showHfDialog<String>(context, (ctx) => PickerBox(
      title: 'Σε ποια κατηγορία ${l.row.label.isEmpty ? 'πάνε' : 'πάει το «${l.row.label}»'};',
      children: [
        CatGrid(cats: db.formCats(l.row.type, l.cat == newCat ? '' : l.cat), sel: l.cat, color: l.row.income ? ctx.hf.inc : ctx.hf.exp, onSelect: (v) => Navigator.pop(ctx, v)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          smallBtn(ctx, '+ Νέα κατηγορία «${imp.newCatOf(l.row).$1}»', () => Navigator.pop(ctx, newCat)),
          smallBtn(ctx, 'Να μην περάσει', () => Navigator.pop(ctx, '#skip')),
        ]),
      ],
    ));
    if (id == null || !mounted) return;
    _do(() => id == '#skip' ? l.skip = true : imp.setCat(l, id));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final open = imp.open.toList();
    final pass = [for (final l in imp.lines) if (l.ready && l.items.any((i) => i.can)) l];
    final done = [for (final l in imp.lines) if (l.ready && !l.items.any((i) => i.can)) l];
    final skip = [for (final l in imp.lines) if (l.skip) l];
    final n = imp.count;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) { if (!did) _close(); },
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          color: c.brandSoft,
          padding: const EdgeInsets.fromLTRB(20, 12, 10, 12),
          child: Row(children: [
            Expanded(child: Text('Από Excel', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: c.ink))),
            IconButton(tooltip: 'Κλείσιμο', onPressed: _close, icon: const Icon(Icons.close_rounded)),
          ]),
        ),
        Flexible(
          child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 20), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _summary(context),
            if (open.isNotEmpty) ...[
              _title(context, open.length == 1 ? 'Θέλει κατηγορία 1 γραμμή' : 'Θέλουν κατηγορία ${open.length} γραμμές'),
              if (open.length > 2) _forAll(context, open),
              for (final l in open) _question(context, l),
            ],
            if (pass.isNotEmpty) ...[
              _title(context, 'Λείπουν από την εφαρμογή'),
              fHint(context, 'Πατήστε μια γραμμή για να δείτε τα ποσά της ή να αλλάξετε κατηγορία.'),
              const SizedBox(height: 6),
              for (final l in pass) _line(context, l),
            ],
            if (done.isNotEmpty) ...[
              _title(context, 'Υπάρχουν ήδη (${done.length})'),
              for (final l in done) _line(context, l),
            ],
            if (skip.isNotEmpty) ...[
              _title(context, 'Δεν θα περάσουν (${skip.length})'),
              for (final l in skip) _line(context, l),
            ],
          ])),
        ),
        Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(children: [
            Expanded(child: Text([
              if (imp.total(income: false) > 0) 'Έξοδα ${eur(imp.total(income: false))}',
              if (imp.total(income: true) > 0) 'Έσοδα ${eur(imp.total(income: true))}',
              if (n == 0) 'Δεν είναι επιλεγμένο κανένα ποσό',
            ].join(' · '), style: TextStyle(color: c.ink3))),
            const SizedBox(width: 10),
            FilledButton(onPressed: n == 0 ? null : _apply, child: Text(n == 1 ? 'Πέρασμα 1 ποσού' : 'Πέρασμα $n ποσών')),
          ]),
        ),
      ]),
    );
  }

  Widget _title(BuildContext context, String t) => Padding(padding: const EdgeInsets.only(top: 22, bottom: 8), child: Text(t, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: context.hf.ink)));

  Widget _summary(BuildContext context) {
    final c = context.hf, t = imp.table;
    final n = t.rows.fold(0, (a, r) => a + r.cells.length);
    final same = imp.lines.expand((l) => l.items).where((i) => i.state == XlState.same).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('«${t.sheet.name}»${t.spec == null ? ' · ${t.year}' : ''}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      if (widget.tables.length > 1) ...[
        const SizedBox(height: 8),
        smallBtn(context, 'Άλλο φύλλο…', _pickTable),
      ],
      if (t.spec case final x?) _list(context, t, x),
      const SizedBox(height: 8),
      if (n == 0) Text('Δεν διαβάστηκε κανένα ποσό. Δείξτε παραπάνω ποια στήλη είναι τι.', style: TextStyle(color: c.ink2, fontSize: 16))
      else Text('${n == 1 ? 'Διαβάστηκε 1 ποσό' : 'Διαβάστηκαν $n ποσά'}. ${same == 0 ? 'Κανένα ποσό δεν υπάρχει ήδη στην εφαρμογή.' : same == 1 ? '1 ποσό υπάρχει ήδη και δεν θα ξαναμπεί.' : '$same ποσά υπάρχουν ήδη και δεν θα ξαναμπούν.'}', style: TextStyle(color: c.ink2, fontSize: 16)),
      if (t.skipped > 0)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('⚠ ${t.skipped == 1 ? '1 γραμμή έχει ποσό χωρίς ημερομηνία και δεν περνάει' : '${t.skipped} γραμμές έχουν ποσό χωρίς ημερομηνία και δεν περνάνε'}.', style: TextStyle(color: c.ink2)),
        ),
      for (final (m, total, rows) in t.mismatches)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('⚠ ${months[m - 1]}: το σύνολο εξόδων στο Excel γράφει ${eur(total)}, αλλά οι γραμμές του βγάζουν ${eur(rows)}. Περνάνε οι γραμμές.', style: TextStyle(color: c.ink2)),
        ),
    ]);
  }

  /// Μόνο σε λίστα: τι είναι τα ποσά, ποιου μήνα, και ποια στήλη είναι τι
  Widget _list(BuildContext context, XlTable t, XlSpec x) {
    final s = t.sheet;
    Widget dd<T>(T value, List<(T, String)> items, ValueChanged<T> on) => DropdownButton<T>(
          value: value, isExpanded: true,
          items: [for (final (v, l) in items) DropdownMenuItem(value: v, child: Text(l, overflow: TextOverflow.ellipsis))],
          onChanged: (v) { if (v != null) on(v); },
        );
    // «B: Ποσό», με ό,τι γράφει πρώτα η στήλη
    String col(int c) {
      final from = x.first > 0 ? x.first - 1 : 0;
      final v = [for (var r = from; r < s.rows && r < from + 20; r++) s.text(r, c)].where((v) => v.isNotEmpty).firstOrNull ?? '';
      return '${c < 26 ? '' : String.fromCharCode(64 + c ~/ 26)}${String.fromCharCode(65 + c % 26)}${v.isEmpty ? '' : ': $v'}';
    }
    final y = int.parse(x.ym.substring(0, 4)), m = int.parse(x.ym.substring(5, 7));
    Widget field(String label, Widget child) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [SizedBox(width: 130, child: Text(label, style: TextStyle(color: context.hf.ink2))), Expanded(child: child)]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (x.needsKind) for (final (k, l) in const [(XlKind.expense, 'Είναι έξοδα'), (XlKind.income, 'Είναι έσοδα'), (XlKind.signed, 'Με «−» τα έξοδα')])
          HfChip(l, sel: x.kind == k, small: true, onTap: () => _spec(x.copy(kind: k))),
        HfChip('Στήλες', sel: _columns, small: true, onTap: () => setState(() => _columns = !_columns)),
      ]),
      if (!x.cols.containsKey(XlRole.date)) ...[
        const SizedBox(height: 8),
        field('Ποιος μήνας;', Row(children: [
          Expanded(child: dd<int>(m, [for (var i = 1; i <= 12; i++) (i, months[i - 1])], (v) => _spec(x.copy(ym: ymOf(y, v))))),
          const SizedBox(width: 10),
          Expanded(child: dd<int>(y, [for (var i = y > now.year ? y : now.year + 1; i >= (y < now.year - 15 ? y : now.year - 15); i--) (i, '$i')], (v) => _spec(x.copy(ym: ymOf(v, m))))),
        ])),
      ],
      if (_columns) ...[
        const SizedBox(height: 8),
        for (final k in XlRole.values)
          field(k.label, dd<int>(x.cols[k] ?? -1, [(-1, '—'), for (var c = 0; c < s.cols; c++) (c, col(c))], (v) => _spec(x.copy(cols: {
            // μία στήλη είναι ένα πράγμα
            for (final e in x.cols.entries) if (e.key != k && e.value != v) e.key: e.value,
            if (v >= 0) k: v,
          })))),
      ],
    ]);
  }

  /// Πολλές γραμμές χωρίς κατηγορία: όλες με ένα πάτημα
  Widget _forAll(BuildContext context, List<XlLine> open) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final income in [false, true])
            if (open.any((l) => l.row.income == income)) ...[
              if (db.formCats(income ? 'income' : 'expense', '').where((c) => foldGreek(strOf(c['name'])) == (income ? 'ΑΛΛΑ ΕΣΟΔΑ' : 'ΔΙΑΦΟΡΑ')).firstOrNull case final x?)
                smallBtn(context, 'Όλα τα ${income ? 'έσοδα' : 'έξοδα'} στην κατηγορία «${x['name']}»', () => _do(() => imp.setAll(strOf(x['id']), income: income))),
              smallBtn(context, 'Νέα κατηγορία για κάθε ${income ? 'έσοδο' : 'έξοδο'}', () => _do(() => imp.setAll(newCat, income: income))),
            ],
        ]),
      );

  static String _label(XlLine l) => l.row.label.isEmpty ? 'Χωρίς περιγραφή' : l.row.label;

  Widget _question(BuildContext context, XlLine l) {
    final c = context.hf;
    return Container(
      key: ValueKey('${l.row.type}|${l.row.label}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.paper2, borderRadius: BorderRadius.circular(18), border: Border.all(color: c.line2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(_label(l), style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800))),
          Text('${l.row.income ? '+' : '−'} ${eur(l.row.cells.fold<double>(0, (a, x) => a + x.amount))}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: l.row.income ? c.inc : c.exp)),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final x in db.formCats(l.row.type, '').take(4)) HfChip('${x['icon']} ${x['name']}', sel: false, onTap: () => _do(() => imp.setCat(l, strOf(x['id'])))),
          HfChip('+ Νέα: ${imp.newCatOf(l.row).$1}', sel: false, onTap: () => _do(() => imp.setCat(l, newCat))),
          HfChip('Άλλο…', sel: false, onTap: () => _pick(l)),
        ]),
      ]),
    );
  }

  Widget _line(BuildContext context, XlLine l) {
    final c = context.hf, on = l.chosen.toList(), open = _shown == l;
    final icon = l.skip ? '✕' : l.cat == newCat ? (imp.newCatOf(l.row).$2 ?? '📦') : db.catIcon(l.cat);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _shown = open ? null : l),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Row(children: [
            SizedBox(width: 34, child: Text(icon, style: const TextStyle(fontSize: 20))),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_label(l), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(l.skip ? 'Δεν τη θέλετε' : [imp.catLabel(l), if (l.person.isNotEmpty) l.person, if (l.items.any((i) => i.can)) '${on.length} από ${l.items.length} ποσά'].join(' · '), style: TextStyle(color: c.ink3, fontSize: 14)),
            ])),
            if (on.isNotEmpty) Text('${l.row.income ? '+' : '−'} ${eur(on.fold<double>(0, (a, i) => a + i.add))}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: l.row.income ? c.inc : c.exp)),
            Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: c.ink3),
          ]),
        ),
      ),
      if (open) Padding(
        padding: const EdgeInsets.only(left: 38, bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          HfChip(l.skip ? 'Διαλέξτε κατηγορία' : 'Αλλαγή κατηγορίας', sel: false, small: true, onTap: () => _pick(l)),
          if (!l.skip) for (final i in l.items) _item(context, l, i),
        ]),
      ),
      Divider(height: 1, color: c.line),
    ]);
  }

  Widget _item(BuildContext context, XlLine l, XlItem i) {
    final c = context.hf;
    final what = switch (i.state) {
      XlState.same => 'υπάρχει ήδη',
      XlState.less => 'η εφαρμογή έχει ${eur(i.have)}, λείπουν ${eur(i.add)}',
      XlState.more => 'η εφαρμογή έχει περισσότερα: ${eur(i.have)}',
      XlState.negative => 'αρνητικό ποσό, δεν περνάει',
      XlState.fresh => i.why,
    };
    return CheckboxListTile(
      value: i.on,
      onChanged: i.can ? (v) => _do(() => i.choice = v == true) : null,
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text('${i.cell.dayKnown ? shortDate(i.cell.date) : i.cell.ym.startsWith('${now.year}') || imp.table.spec == null ? months[i.cell.month - 1] : ymLabel(i.cell.ym)} · ${eur(i.cell.amount)}', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: i.can ? c.ink : c.ink3)),
      subtitle: what.isEmpty && i.cell.note.isEmpty && i.cell.person.isEmpty && !i.cell.asText ? null : Text([
        if (what.isNotEmpty) what,
        if (i.cell.asText) 'στο Excel είναι γραμμένο χωρίς «=»',
        if (i.cell.note.isNotEmpty) i.cell.note,
        if (i.cell.person.isNotEmpty) i.cell.person,
      ].join('\n'), style: TextStyle(color: c.ink3, fontSize: 13.5)),
    );
  }
}
