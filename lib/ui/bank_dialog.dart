// NIKOnomy · «Από PDF τράπεζας»: διαλέγετε το PDF, απαντάτε όπου δεν είναι σίγουρο, και μετά «Πέρασμα».
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app/bank_pdf.dart';
import '../app/errors.dart';
import '../app/state.dart';
import '../core/format.dart';
import '../data/bank_import.dart';
import '../data/bank_statement.dart';
import '../data/db.dart';
import '../data/model.dart';
import '../data/phase5.dart';
import '../data/tx.dart';
import 'forms.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> importBankPdf(BuildContext context, AppState app) async {
  try {
    final f = await FilePicker.pickFile(dialogTitle: 'Διαλέξτε το PDF της τράπεζας', type: FileType.custom, allowedExtensions: ['pdf']);
    if (f == null) return;
    final lines = await pdfLines(await f.readAsBytes(), askPassword: () => context.mounted ? askFilePassword(context, 'Το PDF έχει κωδικό', 'Γράψτε τον κωδικό που δίνει η τράπεζα για να ανοίγει το PDF. Δεν αποθηκεύεται.') : Future.value());
    if (lines == null || !context.mounted) return;
    final st = parseStatement(lines);
    await showBankImport(context, app, BankImport(app.db!, st));
  } catch (e, s) {
    if (e is! BankPdfError) logError(e, s);
    if (context.mounted) await _message(context, e is BankPdfError ? e.message : 'Κάτι πήγε στραβά και το PDF δεν διαβάστηκε. Δεν πέρασε τίποτα.');
  }
}

Future<void> showBankImport(BuildContext context, AppState app, BankImport imp) => showHfDialog<void>(context, (_) => BankImportView(app: app, imp: imp), maxWidth: 820);

Future<void> _message(BuildContext context, String text) => showDialog<void>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => AlertDialog(title: const Text('Το PDF δεν πέρασε'), content: Text(text), actions: [FilledButton(autofocus: true, onPressed: () => Navigator.pop(ctx), child: const Text('Εντάξει'))]),
    );

Future<String?> askFilePassword(BuildContext context, String title, String body) {
  var text = '';
  return showDialog<String>(
    context: context, animationStyle: motionStyle(context),
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(body),
        const SizedBox(height: 12),
        TextField(autofocus: true, obscureText: true, onChanged: (v) => text = v, onSubmitted: (v) => Navigator.pop(ctx, v)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Ακύρωση')),
        FilledButton(onPressed: () => Navigator.pop(ctx, text), child: const Text('Άνοιγμα')),
      ],
    ),
  );
}

class BankImportView extends StatefulWidget {
  const BankImportView({super.key, required this.app, required this.imp});
  final AppState app;
  final BankImport imp;
  @override
  State<BankImportView> createState() => _BankImportViewState();
}

class _BankImportViewState extends State<BankImportView> {
  AppState get app => widget.app;
  Db get db => app.db!;
  BankImport get imp => widget.imp;
  BankStatement get st => imp.st;

  void _do(VoidCallback fn) => setState(fn);

  String _day(String d) { final x = parseDay(d); return '${x.day} ${monthsShort[x.month - 1]}'; }
  String _accName(String id) => id == newCashAcc ? 'Μετρητά (πορτοφόλι)' : db.accLabel(db.accById(id));

  // ======================= πέρασμα =======================
  Future<void> _apply() async {
    final open = imp.open.length;
    if (open > 0 && !await confirmBox(context, open == 1 ? 'Μένει 1 ερώτηση' : 'Μένουν $open ερωτήσεις', body: 'Αυτές οι κινήσεις δεν θα περάσουν τώρα. Όποτε θέλετε, ανοίξτε ξανά το ίδιο PDF: οι υπόλοιπες θα αναγνωριστούν και δεν θα μπουν δύο φορές.', ok: 'Πέρασμα των υπολοίπων')) return;
    if (!mounted) return;
    final r = imp.apply();
    app.changed();
    Navigator.pop(context);
    app.toast(r.count == 1 ? 'Πέρασε 1 κίνηση από το PDF.' : 'Πέρασαν ${r.count} κινήσεις από το PDF.', undo: () { r.undo(); app.changed(); });
  }

  Future<void> _close() async {
    if (imp.items.any((i) => i.touched) && !await confirmBox(context, 'Να κλείσει χωρίς πέρασμα;', body: 'Οι απαντήσεις που δώσατε δεν θα κρατηθούν.', ok: 'Κλείσιμο')) return;
    if (mounted) Navigator.pop(context);
  }

  // ======================= επιλογές =======================
  Future<void> _pickCategory(BankItem i) async {
    final id = await showHfDialog<String>(context, (ctx) => PickerBox(
      title: '${i.note} · ${eur(i.row.amount)}',
      children: [
        CatGrid(cats: db.formCats(i.row.type, i.cat), sel: i.cat, color: i.row.income ? ctx.hf.inc : ctx.hf.exp, onSelect: (v) => Navigator.pop(ctx, v)),
        fHint(ctx, 'Δεν είναι ${i.row.income ? 'έσοδο' : 'έξοδο'};'),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (imp.canRefund(i)) smallBtn(ctx, '↩ Μου τα επέστρεψαν', () => Navigator.pop(ctx, '#refund')),
          smallBtn(ctx, '⇄ Μεταφορά σε δικό μου λογαριασμό', () => Navigator.pop(ctx, '#transfer')),
          smallBtn(ctx, 'Να μην περάσει', () => Navigator.pop(ctx, '#skip')),
        ]),
      ],
    ));
    if (id == null || !mounted) return;
    if (id == '#transfer') return _pickTransfer(i);
    if (id == '#skip') return _do(() => imp.setSkip(i));
    if (id == '#refund') return _answer(i, '');
    _answer(i, id);
  }

  Future<void> _pickTransfer(BankItem i) async {
    final accs = db.payAccounts().where((a) => a['id'] != imp.acc).toList();
    final id = await showHfDialog<String>(context, (ctx) => PickerBox(
      title: i.row.income ? 'Από ποιον λογαριασμό ήρθαν;' : 'Σε ποιον λογαριασμό πήγαν;',
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final a in accs) HfChip(db.accLabel(a), sel: a['id'] == i.other, onTap: () => Navigator.pop(ctx, strOf(a['id']))),
          HfChip('Δεν είναι στην εφαρμογή', sel: false, onTap: () => Navigator.pop(ctx, '')),
        ]),
        fHint(ctx, 'Οι μεταφορές δεν μετράνε στα έσοδα και τα έξοδα.'),
      ],
    ), maxWidth: 560);
    if (id != null) _do(() => imp.setTransfer(i, id));
  }

  void _newCategory(BankItem i) => _do(() {
        final (name, icon) = i.idea!;
        final id = 'c${uid()}';
        db.addCat(i.row.type, name, id, icon: icon);
        app.changed();
        imp.useIdea(i, id);
      });

  /// Για ποιο έξοδο ήταν η επιστροφή
  Future<void> _pickExpense(BankItem i) async {
    final all = imp.refundTargets(i);
    final r = await showHfDialog<int>(context, (ctx) => PickerBox(
      title: 'Για ποιο έξοδο ήταν τα ${eur(i.row.amount)};',
      children: [
        if (all.isEmpty) const EmptyNote('Δεν βρέθηκε έξοδο των τελευταίων 60 ημερών με τόσο ποσό.'),
        for (final (k, x) in all.indexed)
          RowItem(icon: '🧾', title: Text(x.text), sub: _day(x.day), amount: eur(x.left), onTap: () => Navigator.pop(ctx, k)),
        const SizedBox(height: 8),
        smallBtn(ctx, 'Χωρίς συγκεκριμένο έξοδο', () => Navigator.pop(ctx, -1)),
      ],
    ), maxWidth: 560);
    if (r != null) _do(() => i..target = r < 0 ? null : all[r].target..touched = true);
  }

  String _targetName(Object t) => t is BankItem ? '${bankNote(t.row)}, ${_day(t.row.day)}' : '${truthy((t as J)['note']) ? t['note'] : db.catName(strOf(t['categoryId']))}, ${_day(strOf(t['date']))}';

  /// [cat] κενό = «μου τα επέστρεψαν»
  void _set(BankItem i, String cat) => cat.isEmpty ? imp.setRefund(i) : imp.setCategory(i, cat);

  void _answer(BankItem i, String cat) {
    final at = imp.open.toList().indexOf(i), asked = i.ask == BankAsk.category, more = asked ? imp.similar(i) : const <BankItem>[];
    _do(() => _set(i, cat));
    if (more.isEmpty) return;
    final what = i.row.kind == BankKind.person ? (i.row.income ? 'εισπράξεις από άτομα' : 'πληρωμές σε άτομα') : 'παρόμοιες κινήσεις';
    // η ίδια απάντηση για όλες, με ένα πάτημα· εμφανίζεται εκεί που ήταν η κίνηση
    _sameFor = (at: at, cat: cat, items: more, text: 'Και οι άλλες ${more.length} $what ${cat.isEmpty ? 'είναι επιστροφές' : 'στην κατηγορία «${db.catName(cat)}»'};');
  }

  ({int at, String cat, List<BankItem> items, String text})? _sameFor;

  // ======================= οθόνη =======================
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final open = imp.open.toList(), ready = imp.ready.toList(), left = imp.left.toList();
    final same = _sameFor;
    if (same != null) same.items.removeWhere((i) => i.ask != BankAsk.category);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) { if (!did) _close(); },
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          color: c.brandSoft,
          padding: const EdgeInsets.fromLTRB(20, 12, 10, 12),
          child: Row(children: [
            Expanded(child: Text('Από PDF τράπεζας', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: c.ink))),
            IconButton(tooltip: 'Κλείσιμο', onPressed: _close, icon: const Icon(Icons.close_rounded)),
          ]),
        ),
        Flexible(
          // όχι ListView: οι κινήσεις αλλάζουν θέση με κάθε απάντηση και η κύλιση δεν πρέπει να πηδάει
          child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 20), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _summary(context),
            _account(context),
            if (open.isNotEmpty) ...[
              _title(context, open.length == 1 ? 'Θέλει απάντηση 1 κίνηση' : 'Θέλουν απάντηση ${open.length} κινήσεις'),
              for (final (k, i) in open.indexed) ...[
                if (same != null && same.items.isNotEmpty && k == (same.at < open.length ? same.at : 0)) _sameBox(context, same),
                _question(context, i),
              ],
            ],
            if (ready.isNotEmpty) ...[
              _title(context, 'Έτοιμες να περάσουν (${ready.length})'),
              fHint(context, 'Πατήστε μια κίνηση για να αλλάξετε κατηγορία.'),
              if (ready.any((i) => i.act == BankAct.transfer && i.row.kind == BankKind.atm && !i.row.income))
                fHint(context, 'Οι αναλήψεις μπαίνουν στα μετρητά σας. Όταν τα ξοδεύετε, γράψτε «Νέο έξοδο» με πληρωμή από τα μετρητά.'),
              const SizedBox(height: 6),
              for (final i in ready) _row(context, i),
            ],
            if (left.isNotEmpty) ...[
              _title(context, 'Δεν θα περάσουν (${left.length})'),
              for (final i in left) _row(context, i),
            ],
          ])),
        ),
        Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(children: [
            Expanded(child: Text(open.isEmpty ? 'Δεν μένει καμία ερώτηση' : open.length == 1 ? 'Μένει 1 ερώτηση' : 'Μένουν ${open.length} ερωτήσεις', style: TextStyle(color: c.ink3))),
            FilledButton(onPressed: ready.isEmpty && !left.any((i) => i.act == BankAct.same && !i.known) ? null : _apply, child: Text(ready.length == 1 ? 'Πέρασμα 1 κίνησης' : 'Πέρασμα ${ready.length} κινήσεων')),
          ]),
        ),
      ]),
    );
  }

  Widget _title(BuildContext context, String t) => Padding(padding: const EdgeInsets.only(top: 22, bottom: 8), child: Text(t, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: context.hf.ink)));

  Widget _summary(BuildContext context) {
    final c = context.hf;
    Widget part(String l, double v, Color col) => Text.rich(TextSpan(children: [TextSpan(text: '$l '), TextSpan(text: eur(v), style: TextStyle(fontWeight: FontWeight.w800, color: col))]), style: TextStyle(color: c.ink2, fontSize: 16));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${st.bank} …${st.last4} · ${st.label}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Wrap(spacing: 18, runSpacing: 4, children: [part('Μπήκαν', st.sum(income: true), c.inc), part('Βγήκαν', st.sum(income: false), c.exp), part('Τελικό υπόλοιπο', st.closing, c.ink)]),
      const SizedBox(height: 4),
      Text('✓ Διαβάστηκαν ${st.rows.length} κινήσεις και συμφωνούν με το υπόλοιπο της τράπεζας.', style: TextStyle(color: c.inc, fontWeight: FontWeight.w600)),
    ]);
  }

  Widget _account(BuildContext context) {
    final accs = db.payAccounts().where((a) => a['kind'] != 'cash');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title(context, 'Ποιος λογαριασμός της εφαρμογής είναι;'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final a in accs) HfChip(db.accLabel(a), sel: imp.acc == a['id'], onTap: () => _do(() => imp.setAcc(strOf(a['id'])))),
        HfChip('+ Νέος: ${st.bank} …${st.last4}', sel: imp.acc == newBankAcc, onTap: () => _do(() => imp.setAcc(newBankAcc))),
        HfChip('Χωρίς λογαριασμό', sel: imp.acc.isEmpty, onTap: () => _do(() => imp.setAcc(''))),
      ]),
      if (imp.acc.isNotEmpty)
        CheckboxListTile(
          value: imp.setBalance,
          onChanged: (v) => _do(() => imp.setBalance = v == true),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text('Να γραφτεί και το υπόλοιπο: ${eur(st.closing)} στις ${shortDate(st.date)}'),
        ),
    ]);
  }

  Widget _box(BuildContext context, Widget child, {Color? color, Key? key}) {
    final c = context.hf;
    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: color ?? c.paper2, borderRadius: BorderRadius.circular(18), border: Border.all(color: c.line2)),
      child: child,
    );
  }

  Widget _sameBox(BuildContext context, ({int at, String cat, List<BankItem> items, String text}) s) => _box(
        context,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          fHint(context, [for (final i in s.items) '${i.row.text} ${eur(i.row.amount)}'].join(' · ')),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            smallBtn(context, 'Ναι, όλες', () => _do(() { for (final i in s.items) { _set(i, s.cat); } _sameFor = null; }), primary: true),
            smallBtn(context, 'Όχι, μία μία', () => _do(() => _sameFor = null)),
          ]),
        ]),
        color: context.hf.brandSoft,
      );

  Widget _amount(BuildContext context, BankRow r) => Text('${r.income ? '+' : '−'} ${eur(r.amount)}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: r.income ? context.hf.inc : context.hf.exp, fontFeatures: const [FontFeature.tabularFigures()]));

  Widget _question(BuildContext context, BankItem i) {
    final c = context.hf, r = i.row;
    final kind = switch (r.kind) { BankKind.card => 'Κάρτα', BankKind.person => r.income ? 'Από άτομο' : 'Σε άτομο', BankKind.order => 'Εντολή πληρωμής', _ => '' };
    final (text, actions) = switch (i.ask) {
      BankAsk.duplicate => ('Μοιάζει να υπάρχει ήδη. Είναι η ίδια κίνηση;', <Widget>[
          smallBtn(context, 'Ναι, είναι η ίδια', () => _do(() => imp.yes(i)), primary: true),
          smallBtn(context, 'Όχι, είναι διαφορετική', () => _do(() => imp.no(i))),
        ]),
      BankAsk.planned => ('Είναι αυτό το πάγιο που περιμένατε;', <Widget>[
          smallBtn(context, 'Ναι, πληρώθηκε', () => _do(() => imp.yes(i)), primary: true),
          smallBtn(context, 'Όχι, είναι άλλο', () => _do(() => imp.no(i))),
        ]),
      BankAsk.transfer => ('Είναι μεταφορά ανάμεσα σε δικούς σας λογαριασμούς;', <Widget>[
          smallBtn(context, 'Ναι, μεταφορά', () => _pickTransfer(i), primary: true),
          smallBtn(context, 'Όχι', () => _do(() => imp.no(i))),
        ]),
      _ => (imp.canRefund(i) ? 'Σας επέστρεψαν χρήματα ή είναι έσοδο;' : 'Σε ποια κατηγορία;', <Widget>[
          if (imp.canRefund(i)) HfChip('↩ Μου τα επέστρεψαν', sel: true, color: c.brand, onTap: () => _answer(i, '')),
          if (i.idea case (final name, final icon)) HfChip('+ $icon $name', sel: true, color: c.brand, onTap: () => _newCategory(i)),
          for (final x in db.formCats(r.type, '').take(5)) HfChip('${x['icon']} ${x['name']}', sel: x['id'] == i.cat, color: c.brand, onTap: () => _answer(i, strOf(x['id']))),
          HfChip('Άλλο…', sel: false, onTap: () => _pickCategory(i)),
        ]),
    };
    return _box(
      context,
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.text, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
            Text([_day(r.day), kind].where((s) => s.isNotEmpty).join(' · '), style: TextStyle(color: c.ink3, fontSize: 14)),
          ])),
          const SizedBox(width: 10),
          _amount(context, r),
        ]),
        if (i.existing != null) _existing(context, i),
        Padding(padding: const EdgeInsets.only(top: 10, bottom: 8), child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600))),
        Wrap(spacing: 8, runSpacing: 8, children: actions),
      ]),
      key: ValueKey(i.ref),
    );
  }

  /// Η κίνηση της εφαρμογής, κάτω από της τράπεζας, για σύγκριση
  Widget _existing(BuildContext context, BankItem i) {
    final c = context.hf, x = i.existing!, move = x['categoryId'] == null;
    final title = move ? strOf(x['text']) : '${db.catIcon(strOf(x['categoryId']))} ${db.catName(strOf(x['categoryId']))}';
    final note = move ? '' : strOf(x['note']);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(color: c.warnSoft, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Στην εφαρμογή', style: TextStyle(color: c.ink3, fontSize: 13)),
          Text('$title${note.isEmpty ? '' : ' – $note'}', style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(x['dayKnown'] == false ? dateLabel(x) : _day(strOf(x['date'])), style: TextStyle(color: c.ink3, fontSize: 14)),
        ])),
        Text(eur(move ? numOf(x['amount']).abs() : db.paidOf(x)), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
      ]),
    );
  }

  Widget _row(BuildContext context, BankItem i) {
    final c = context.hf, r = i.row;
    final (icon, what) = switch (i.act) {
      BankAct.add => (db.catIcon(i.cat), [db.catName(i.cat), if (i.tenantId.isNotEmpty) strOf(db.tenantById(i.tenantId)?['name'])].join(' · ')),
      BankAct.planned => (db.catIcon(i.cat), 'Πάγιο: σημειώνεται ως πληρωμένο${(db.paidOf(i.existing!) - r.amount).abs() < .005 ? '' : ' (από ${eur(db.paidOf(i.existing!))})'}'),
      BankAct.transfer when r.kind == BankKind.atm && i.other.isNotEmpty => ('💵', '${r.income ? 'Από' : 'Στα'} «${_accName(i.other)}»${switch (imp.balanceSetAfter(i)) { null => '', final d => '. Το υπόλοιπό τους μένει όπως το γράψατε στις ${shortDate(d)}' }}'),
      BankAct.transfer => (r.kind == BankKind.atm ? '💵' : '🏦', imp.acc.isEmpty && i.other.isEmpty ? 'Μεταφορά: δεν γράφεται πουθενά χωρίς λογαριασμό' : 'Μεταφορά${i.other.isEmpty ? '' : ' ${r.income ? 'από' : 'σε'} ${_accName(i.other)}'}, δεν μετράει ως ${r.income ? 'έσοδο' : 'έξοδο'}'),
      BankAct.refund => ('🤝', i.target == null ? 'Επιστροφή, δεν μετράει ως έσοδο' : 'Επιστροφή, αφαιρείται από: ${_targetName(i.target!)}'),
      BankAct.same => ('✓', i.known ? 'Έχει περάσει ήδη από PDF' : 'Υπάρχει ήδη στην εφαρμογή'),
      BankAct.skip => ('✕', 'Δεν τη θέλετε'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: i.known ? null : () => _pickCategory(i),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 34, child: Text(icon, style: const TextStyle(fontSize: 20))),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(i.note.isEmpty ? r.text : i.note, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text('${_day(r.day)} · $what', style: TextStyle(color: c.ink3, fontSize: 14)),
            ])),
            const SizedBox(width: 10),
            _amount(context, r),
          ]),
        ),
      ),
      if (i.act == BankAct.refund)
        Padding(
          padding: const EdgeInsets.only(left: 38, bottom: 8),
          child: Align(alignment: Alignment.centerLeft, child: HfChip(i.target == null ? 'Για ποιο έξοδο ήταν;' : 'Αλλαγή εξόδου', sel: false, small: true, onTap: () => _pickExpense(i))),
        ),
      if (i.act == BankAct.add && i.recHint)
        Padding(
          padding: const EdgeInsets.only(left: 38, bottom: 8),
          child: Align(alignment: Alignment.centerLeft, child: HfChip(i.makeRec ? '✓ Θα γίνει πάγιο, κάθε μήνα' : 'Έρχεται κάθε μήνα; Να γίνει πάγιο', sel: i.makeRec, small: true, color: c.brand, onTap: () => _do(() => i.makeRec = !i.makeRec))),
        ),
      Divider(height: 1, color: c.line),
    ]);
  }
}

/// Παράθυρο με μία επιλογή
class PickerBox extends StatelessWidget {
  const PickerBox({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 10, 4),
          child: Row(children: [
            Expanded(child: Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
            IconButton(tooltip: 'Κλείσιμο', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
          ]),
        ),
        Flexible(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children))),
      ]);
}
