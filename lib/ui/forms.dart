// HomeFlow · Φόρμες: νέα κίνηση (form.js), πάγιο, δική μου υπενθύμιση (extras.js)
import 'dart:async';

import 'package:flutter/material.dart';
import 'attach.dart';
import 'package:flutter/services.dart';

import '../app/state.dart';
import '../core/format.dart';
import '../data/db.dart';
import '../data/model.dart';
import '../data/tx.dart';
import 'forms3.dart';
import 'search.dart';
import 'theme.dart';

/// Ανοίγει τα παράθυρα από οπουδήποτε (υπενθυμίσεις, ημερολόγιο, αναζήτηση)
class AppHooks implements UiHooks {
  AppHooks(this.app);
  final AppState app;
  BuildContext? get _ctx => app.navKey.currentContext;

  @override
  void openTx(String type, {String? id, TxDraft? preset}) { final c = _ctx; if (c != null) openTxForm(c, app, type, id: id, preset: preset); }
  @override
  void openNote([String? id]) { final c = _ctx; if (c != null) openNoteDialog(c, app, id); }
  @override
  void openSearch() { final c = _ctx; if (c != null) openSearchPalette(c, app); }
  @override
  void openP3(String action, Map<String, dynamic> args) { final c = _ctx; if (c != null) runP3(c, app, action, args); }
  @override
  void checkMonthClose() {
    final c = _ctx;
    final d = app.db;
    if (c == null || d == null || app.locked) return;
    // περιμένει να μην είναι ανοιχτό κάποιο παράθυρο
    if (Navigator.of(c).canPop()) { Future.delayed(const Duration(seconds: 5), checkMonthClose); return; }
    runMonthClose(c, app);
  }
}

// ======================= κοινά κομμάτια =======================
bool _wide(BuildContext context) => MediaQuery.sizeOf(context).width >= 720;

/// Παράθυρο: στο κινητό γεμίζει την οθόνη
Future<T?> showHfDialog<T>(BuildContext context, Widget Function(BuildContext) builder, {double maxWidth = 680}) => showDialog<T>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _wide(ctx)
          ? Dialog(
              clipBehavior: Clip.antiAlias,
              insetPadding: const EdgeInsets.all(24),
              child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: MediaQuery.sizeOf(ctx).height * .92), child: builder(ctx)),
            )
          : Dialog.fullscreen(child: SafeArea(child: builder(ctx))),
    );

Future<bool> confirmBox(BuildContext context, String title, {String body = '', String ok = 'Ναι', bool danger = false}) async {
  final c = context.hf;
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: body.isEmpty ? null : Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Όχι')),
        FilledButton(autofocus: true, style: danger ? FilledButton.styleFrom(backgroundColor: c.exp) : null, onPressed: () => Navigator.pop(ctx, true), child: Text(ok)),
      ],
    ),
  );
  return r == true;
}

/// «Κουμπάκι» επιλογής
class HfChip extends StatelessWidget {
  const HfChip(this.label, {super.key, required this.sel, required this.onTap, this.color, this.small = false});
  final String label;
  final bool sel, small;
  final VoidCallback onTap;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final col = color ?? c.brand;
    return Material(
      color: sel ? col.withValues(alpha: c.dark ? .32 : .14) : c.soft,
      shape: StadiumBorder(side: BorderSide(color: sel ? col : c.line2, width: sel ? 2 : 1)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: small ? 10 : 14, vertical: small ? 5 : 8),
          child: Text(label, style: TextStyle(fontSize: small ? 13.5 : 15, fontWeight: sel ? FontWeight.w800 : FontWeight.w600, color: sel ? c.ink : c.ink2)),
        ),
      ),
    );
  }
}

Widget _label(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(text, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: context.hf.ink)),
    );

Widget _hint(BuildContext context, String text, {Color? color}) =>
    Padding(padding: const EdgeInsets.only(top: 6), child: Text(text, style: TextStyle(fontSize: 13.5, color: color ?? context.hf.ink3)));

/// Πλέγμα κατηγοριών
class CatGrid extends StatelessWidget {
  const CatGrid({super.key, required this.cats, required this.sel, required this.onSelect, required this.color, this.more});
  final List<J> cats;
  final String sel;
  final ValueChanged<String> onSelect;
  final Color color;
  final Widget? more;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return LayoutBuilder(builder: (ctx, bc) {
      final cols = bc.maxWidth >= 560 ? 4 : bc.maxWidth >= 360 ? 3 : 2;
      final w = (bc.maxWidth - (cols - 1) * 8) / cols;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final cat in cats)
          SizedBox(
            width: w,
            child: Material(
              color: cat['id'] == sel ? color.withValues(alpha: c.dark ? .32 : .14) : c.soft,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: cat['id'] == sel ? color : c.line2, width: cat['id'] == sel ? 2 : 1)),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => onSelect(strOf(cat['id'])),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  child: Row(children: [
                    Text(strOf(cat['icon']).isEmpty ? '❔' : strOf(cat['icon']), style: const TextStyle(fontSize: 20)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(strOf(cat['name']), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: cat['id'] == sel ? FontWeight.w800 : FontWeight.w600, fontSize: 14.5))),
                  ]),
                ),
              ),
            ),
          ),
        if (more != null) SizedBox(width: w, child: more),
      ]);
    });
  }
}

/// Επιλογή λογαριασμού (accPicker)
class AccPicker extends StatelessWidget {
  const AccPicker({super.key, required this.db, required this.type, required this.sel, required this.onSelect});
  final Db db;
  final String type, sel;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) {
    final all = db.payAccounts();
    if (all.isEmpty) return const SizedBox.shrink();
    final top = db.topAccounts(sel);
    final cur = db.accById(sel);
    final others = all.where((a) => !top.contains(a)).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _label(context, type == 'expense' ? '💳 Από ποιον λογαριασμό πληρώθηκε;' : '🏦 Σε ποιον λογαριασμό μπήκαν;'),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        HfChip('Κανένας / δεν ξέρω', sel: sel.isEmpty, onTap: () => onSelect('')),
        for (final a in top) HfChip(db.accLabel(a), sel: a['id'] == sel, onTap: () => onSelect(strOf(a['id']))),
        if (others.isNotEmpty)
          PopupMenuButton<String>(
            tooltip: 'Άλλος λογαριασμός',
            onSelected: onSelect,
            itemBuilder: (_) => [for (final a in others) PopupMenuItem(value: strOf(a['id']), child: Text('${db.accLabel(a)}${truthy(a['owner']) ? ' (${a['owner']})' : ''}'))],
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8), child: Text(top.isEmpty ? 'Διαλέξτε λογαριασμό… ▾' : 'Άλλος λογαριασμός… ▾', style: TextStyle(color: context.hf.brand, fontWeight: FontWeight.w700))),
          ),
      ]),
      if (cur != null) _hint(context, 'Υπόλοιπο τώρα: ${eur(db.accBalanceAt(cur)?.balance ?? 0)}'),
    ]);
  }
}

/// Μεγάλο πεδίο ποσού, με πράξεις (50+39+12,5)
class AmountField extends StatelessWidget {
  const AmountField({super.key, required this.ctl, this.onSubmit, this.autofocus = false, this.big = true, this.hint = '0', this.suffix = '€', this.onChanged});
  final TextEditingController ctl;
  final VoidCallback? onSubmit;
  final bool autofocus, big;
  final String hint, suffix;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return TextField(
      controller: ctl,
      onChanged: onChanged,
      autofocus: autofocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,.+\-*/() €]'))],
      style: TextStyle(fontSize: big ? 34 : 22, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()]),
      decoration: InputDecoration(hintText: hint, suffixText: suffix, suffixStyle: TextStyle(fontSize: big ? 26 : 20, fontWeight: FontWeight.w700, color: c.ink2)),
      onSubmitted: (_) => onSubmit?.call(),
    );
  }
}

/// «= 101,50 €» ή «Δεν καταλαβαίνω το ποσό»
Widget calcHint(BuildContext context, String raw) {
  if (raw.trim().isEmpty) return const SizedBox.shrink();
  final amt = parseAmount(raw);
  if (amt == null) return const SizedBox.shrink();
  if (amt.isNaN) return _hint(context, 'Δεν καταλαβαίνω το ποσό', color: context.hf.exp);
  return isFormula(raw) ? _hint(context, '= ${eur(amt)}', color: context.hf.ink) : const SizedBox.shrink();
}

Widget _errorBox(BuildContext context, String err) {
  final c = context.hf;
  return Container(
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: c.expSoft, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.exp.withValues(alpha: .5))),
    child: Text(err, style: TextStyle(color: c.exp, fontWeight: FontWeight.w800)),
  );
}

Widget _head(BuildContext context, String title, Color col, List<Widget> actions) {
  final c = context.hf;
  return Container(
    color: col.withValues(alpha: c.dark ? .28 : .12),
    padding: const EdgeInsets.fromLTRB(20, 12, 10, 12),
    child: Row(children: [
      Expanded(child: Text(title, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: c.ink))),
      ...actions,
    ]),
  );
}

/// Επιλογή μήνα (μορφή «2026-10»)
Future<String?> pickMonth(BuildContext context, String initial, {String title = 'Διαλέξτε μήνα'}) {
  var y = RegExp(r'^\d{4}-\d{2}$').hasMatch(initial) ? int.parse(initial.substring(0, 4)) : now.year;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final c = ctx.hf;
      return AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 340,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(tooltip: 'Προηγούμενη χρονιά', onPressed: () => set(() => y--), icon: const Icon(Icons.chevron_left_rounded)),
              Text('$y', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              IconButton(tooltip: 'Επόμενη χρονιά', onPressed: () => set(() => y++), icon: const Icon(Icons.chevron_right_rounded)),
            ]),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              childAspectRatio: 2.2,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              children: [
                for (var m = 1; m <= 12; m++)
                  HfChip(monthsShort[m - 1], sel: ymOf(y, m) == initial, color: c.brand, onTap: () => Navigator.pop(ctx, ymOf(y, m))),
              ],
            ),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Άκυρο'))],
      );
    }),
  );
}

Future<String?> pickDay(BuildContext context, String initial) async {
  final d = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(initial) ? parseDay(initial) : now;
  final r = await showDatePicker(context: context, initialDate: d, firstDate: DateTime(2000), lastDate: DateTime(now.year + 10, 12, 31), locale: const Locale('el'));
  return r == null ? null : dayStr(r);
}

// ======================= φόρμα κίνησης =======================
Future<void> openTxForm(BuildContext context, AppState app, String type, {String? id, TxDraft? preset}) {
  final db = app.db!;
  TxDraft f;
  if (id != null) {
    final t = db.transactions.where((x) => x['id'] == id).firstOrNull;
    if (t == null) return Future.value();
    f = TxDraft.of(t, db.paidOf(t));
  } else {
    f = preset ?? TxDraft(type: type);
    f.type = type.isEmpty ? f.type : type;
    // Αν βλέπουμε άλλον μήνα στην αρχική, προτείνουμε μέρα εκείνου του μήνα
    if (preset == null && app.page == 'home' && !(app.year == now.year && app.month == now.month)) f.date = '${app.year}-${pad(app.month)}-01';
  }
  return showHfDialog<void>(context, (ctx) => TxForm(app: app, draft: f));
}

class TxForm extends StatefulWidget {
  const TxForm({super.key, required this.app, required this.draft});
  final AppState app;
  final TxDraft draft;
  @override
  State<TxForm> createState() => _TxFormState();
}

class _TxFormState extends State<TxForm> {
  late TxDraft f = widget.draft;
  late final amountCtl = TextEditingController(text: f.amountStr);
  late final noteCtl = TextEditingController(text: f.note);
  final amountFocus = FocusNode();
  bool more = false;
  String error = '';
  Db get db => widget.app.db!;

  @override
  void initState() {
    super.initState();
    amountCtl.addListener(() { if (f.amountStr != amountCtl.text) setState(() => f.amountStr = amountCtl.text); });
    noteCtl.addListener(() => f.note = noteCtl.text.trim());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      amountFocus.requestFocus();
      amountCtl.selection = TextSelection(baseOffset: 0, extentOffset: amountCtl.text.length);
    });
  }

  @override
  void dispose() { amountCtl.dispose(); noteCtl.dispose(); amountFocus.dispose(); super.dispose(); }

  bool get isExp => f.type == 'expense';

  Future<void> _close() async {
    if (f.id == null && (f.amountStr.isNotEmpty || f.categoryId.isNotEmpty)) {
      if (!await confirmBox(context, 'Να κλείσει χωρίς αποθήκευση;', body: 'Ό,τι γράψατε θα χαθεί.', ok: 'Ναι, κλείσιμο', danger: true)) { amountFocus.requestFocus(); return; }
    }
    if (mounted) Navigator.pop(context);
  }

  void _save({bool next = false}) {
    f.note = noteCtl.text.trim();
    final err = widget.app.saveTx(f, next: next);
    if (err != null) {
      setState(() { error = err; if (err.contains('ημερομηνία')) more = true; });
      if (err.contains('ποσό')) amountFocus.requestFocus();
      return;
    }
    if (!next) { Navigator.pop(context); return; }
    // «Και άλλο»: η φόρμα ξανανοίγει με την ίδια ημερομηνία, λογαριασμό, άτομο και τρόπο
    setState(() {
      f = TxDraft(type: f.type)
        ..date = f.date
        ..dayKnown = f.dayKnown
        ..accountId = f.accountId
        ..accTouched = f.accTouched
        ..person = f.person
        ..method = f.method
        ..batchCount = f.batchCount + 1;
      amountCtl.text = '';
      noteCtl.text = '';
      error = '';
    });
    amountFocus.requestFocus();
  }

  Future<void> _delete() async {
    final t = db.transactions.where((x) => x['id'] == f.id).firstOrNull;
    if (t == null) return;
    if (!await confirmBox(context, 'Να διαγραφεί η κίνηση ${eur(numOf(t['amount']))} – ${db.catName(t['categoryId'])};', ok: 'Διαγραφή', danger: true)) return;
    widget.app.deleteTx(f.id!);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final col = isExp ? c.exp : c.inc;
    final amt = parseAmount(f.amountStr);
    final today = todayStr(), yest = shiftDay(today, -1);
    final persons = [for (final p in (db.settings['persons'] as List?) ?? const []) strOf(p)];
    final methods = [for (final m in (db.settings['methods'] as List?) ?? const []) strOf(m)];
    final tenantsHere = db.formTenants(f);
    final isRentCat = tenantsHere.isNotEmpty || (f.type == 'income' && db.tenants.isNotEmpty && f.categoryId.isNotEmpty && f.categoryId == db.rentCatId());
    final cats = db.formCats(f.type, f.categoryId);
    const lim = 6;
    final few = !f.allCats && cats.length > lim + 1;
    var shown = few ? cats.take(lim).toList() : cats;
    if (few && f.categoryId.isNotEmpty && !shown.any((x) => x['id'] == f.categoryId)) shown = [...shown.take(lim - 1), db.catById(f.categoryId)!];
    final notes = f.categoryId.isNotEmpty ? db.frequentNotes(f.categoryId) : const <String>[];
    final ten = db.formTenant(f);
    final share = ten != null ? db.shareOf(ten) : 100;
    final covers = db.coverOptions(f, amt);
    final acc = db.accById(f.accountId);
    final dLbl = !f.dayKnown ? months[int.parse(f.date.substring(5, 7)) - 1] : f.date == today ? 'Σήμερα' : f.date == yest ? 'Χθες' : shortDate(f.date);
    final nAtt = (f.attachments ?? const []).length;
    final pills = [
      ('📅', dLbl),
      if (db.payAccounts().isNotEmpty) (isExp ? '💳' : '🏦', acc != null ? db.accLabel(acc) : 'Χωρίς λογαριασμό'),
      if (persons.isNotEmpty) ('👤', f.person.isEmpty ? 'Όλοι' : f.person),
      if (f.method.isNotEmpty) ('🪙', f.method),
      if (nAtt > 0) ('📎', '$nAtt'),
      if (f.planned) ('⏳', 'Δεν έγινε ακόμα'),
      if (f.makeRecurring) ('🔁', 'Κάθε μήνα'),
    ];
    final title = f.tenantId.isNotEmpty && isRentCat
        ? (f.id != null ? 'Αλλαγή πληρωμής ενοικίου' : 'Πληρωμή ενοικίου')
        : f.id != null ? (isExp ? 'Αλλαγή εξόδου' : 'Αλλαγή εσόδου') : (isExp ? 'Νέο έξοδο' : 'Νέο έσοδο');

    final body = <Widget>[
      // ---------- ποσό ----------
      _label(context, 'Πόσα;'),
      Focus(focusNode: amountFocus, skipTraversal: true, child: AmountField(ctl: amountCtl, onSubmit: _save)),
      calcHint(context, f.amountStr),
      if (ten != null && share != 100)
        _hint(context, 'Γράψτε όσα έδωσε ο ενοικιαστής. Στα έσοδα μπαίνει το δικό μας ${jsNum(share)}%: ${amt != null && !amt.isNaN ? eur(amt * share / 100) : '—'}', color: c.ink2),
      // ---------- κατηγορία ----------
      _label(context, 'Για τι;'),
      CatGrid(
        cats: shown,
        sel: f.categoryId,
        color: col,
        onSelect: (id) => setState(() {
          f.categoryId = id;
          error = '';
          if (f.id == null && !f.accTouched) f.accountId = db.suggestAcc(id);
        }),
        more: few
            ? OutlinedButton(
                style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), padding: const EdgeInsets.symmetric(vertical: 13)),
                onPressed: () => setState(() => f.allCats = true),
                child: Text('＋ Άλλο… (${cats.length - shown.length})'),
              )
            : null,
      ),
      if (!few && cats.length > lim + 1)
        Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => setState(() => f.allCats = false), child: const Text('▴ Μόνο οι συχνές'))),
      // ---------- ενοικιαστής ----------
      if (tenantsHere.isNotEmpty) ...[
        _label(context, 'Ποιος ενοικιαστής πλήρωσε;'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in tenantsHere)
            HfChip('🏠 ${t['name']}${truthy(t['property']) ? ' (${t['property']})' : ''}', sel: f.tenantId == t['id'], color: c.inc,
                onTap: () => setState(() => f.tenantId = f.tenantId == t['id'] ? '' : strOf(t['id']))),
        ]),
      ],
      if (covers != null) ...[
        _label(context, '📅 Το ποσό είναι πάνω από ένα ενοίκιο. Για ποιους μήνες είναι;'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in covers) HfChip(o.label, sel: o.k == f.covers.join(','), color: c.inc, onTap: () => setState(() => f.covers = o.k.isEmpty ? [] : o.k.split(','))),
        ]),
        _hint(context, 'Αν είναι για δύο μήνες, φαίνονται και οι δύο πληρωμένοι. Αν είναι ενοίκιο και κάτι παραπάνω για παλιά χρωστούμενα, διαλέξτε το πρώτο.'),
      ],
      // ---------- σημείωση ----------
      const SizedBox(height: 16),
      TextField(
        controller: noteCtl,
        decoration: const InputDecoration(hintText: '✏️ Σημείωση (αν θέλετε) – π.χ. λαϊκή, φαρμακείο'),
        onSubmitted: (_) => _save(),
      ),
      if (notes.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final n in notes.take(4)) HfChip(n, small: true, sel: n == noteCtl.text.trim(), onTap: () => setState(() => noteCtl.text = noteCtl.text.trim() == n ? '' : n)),
          ]),
        ),
      // ---------- σύνοψη και «Αλλαγή» ----------
      const SizedBox(height: 14),
      Material(
        color: c.soft,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: c.line2)),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => more = !more),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              Expanded(
                child: Wrap(spacing: 8, runSpacing: 6, children: [
                  for (final (i, t) in pills)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: c.dark ? const Color(0x22FFFFFF) : Colors.white, borderRadius: BorderRadius.circular(20)),
                      child: Text('$i $t', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    ),
                ]),
              ),
              Text(more ? 'Λιγότερα ▴' : 'Αλλαγή ▾', style: TextStyle(color: c.brand, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      ),
      if (more) ...[
        _label(context, '📅 Πότε;'),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          HfChip('Σήμερα', sel: f.dayKnown && f.date == today, onTap: () => setState(() { f.date = today; f.dayKnown = true; })),
          HfChip('Χθες', sel: f.dayKnown && f.date == yest, onTap: () => setState(() { f.date = yest; f.dayKnown = true; })),
          HfChip('📅 ${f.dayKnown && f.date != today && f.date != yest ? shortDate(f.date) : 'Άλλη μέρα…'}', sel: f.dayKnown && f.date != today && f.date != yest, onTap: () async {
            final d = await pickDay(context, f.date);
            if (d != null) setState(() { f.date = d; f.dayKnown = true; });
          }),
        ]),
        if (!f.dayKnown) _hint(context, 'Από το Excel: ξέρουμε μόνο τον μήνα (${months[int.parse(f.date.substring(5, 7)) - 1]}).'),
        AccPicker(db: db, type: f.type, sel: f.accountId, onSelect: (v) => setState(() { f.accountId = v; f.accTouched = true; })),
        if (persons.isNotEmpty) ...[
          _label(context, '👤 Ποιος;'),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final p in ['', ...persons]) HfChip(p.isEmpty ? 'Όλοι / —' : p, sel: f.person == p, onTap: () => setState(() => f.person = p))]),
        ],
        if (methods.isNotEmpty) ...[
          _label(context, '🪙 Πώς πληρώθηκε;'),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final m in ['', ...methods]) HfChip(m.isEmpty ? '—' : m, sel: f.method == m, onTap: () => setState(() => f.method = m))]),
        ],
        _label(context, '📎 Απόδειξη ή άλλο έγγραφο'),
        AttBlock(app: widget.app, list: f.attachments ?? const [], title: 'Επιλέξτε αρχείο (π.χ. απόδειξη, λογαριασμός)', onChanged: (n) => setState(() => f.attachments = n)),
        const SizedBox(height: 10),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: f.planned,
          onChanged: (v) => setState(() => f.planned = v == true),
          title: const Text('⏳ Δεν έχει γίνει ακόμα (προγραμματισμένο)'),
        ),
        if (f.id == null && f.recurringId.isEmpty && f.tenantId.isEmpty)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: f.makeRecurring,
            onChanged: (v) => setState(() => f.makeRecurring = v == true),
            title: const Text('🔁 Να γίνεται κάθε μήνα (πάγιο)'),
          ),
      ],
      if (error.isNotEmpty) _errorBox(context, error),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) _close(); },
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _head(context, '$title${f.batchCount > 0 ? ' · πέρασαν ${f.batchCount}' : ''}', col, [
          if (f.id == null && f.tenantId.isEmpty)
            TextButton(onPressed: () => setState(() { f.type = isExp ? 'income' : 'expense'; f.categoryId = ''; error = ''; }), child: Text(isExp ? 'Είναι έσοδο;' : 'Είναι έξοδο;')),
          IconButton(tooltip: 'Κλείσιμο (Esc)', onPressed: _close, icon: const Icon(Icons.close_rounded)),
        ]),
        Flexible(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body))),
        Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
            f.id != null
                ? TextButton.icon(onPressed: _delete, style: TextButton.styleFrom(foregroundColor: c.exp), icon: const Icon(Icons.delete_outline_rounded), label: const Text('Διαγραφή'))
                : TextButton(onPressed: _close, child: Text(f.batchCount > 0 ? 'Τέλος' : 'Ακύρωση')),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (f.id == null && f.tenantId.isEmpty)
                Tooltip(message: 'Αποθηκεύει και ανοίγει αμέσως νέα, με την ίδια ημερομηνία και λογαριασμό', child: OutlinedButton(onPressed: () => _save(next: true), child: const Text('＋ Και άλλο'))),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: col, padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 15)),
                onPressed: _save,
                child: const Text('✓ Αποθήκευση', style: TextStyle(fontSize: 16)),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

// ======================= πάγιο =======================
Future<void> openRecDialog(BuildContext context, AppState app, {String type = 'expense', J? r}) =>
    showHfDialog<void>(context, (ctx) => RecForm(app: app, draft: r != null ? RecDraft.of(r) : RecDraft(type: type)));

class RecForm extends StatefulWidget {
  const RecForm({super.key, required this.app, required this.draft});
  final AppState app;
  final RecDraft draft;
  @override
  State<RecForm> createState() => _RecFormState();
}

class _RecFormState extends State<RecForm> {
  late final d = widget.draft;
  late final amountCtl = TextEditingController(text: d.amountStr);
  late final noteCtl = TextEditingController(text: d.note);
  late final dayCtl = TextEditingController(text: '${d.day}');
  late final totalCtl = TextEditingController(text: d.totalStr);
  String error = '';
  Db get db => widget.app.db!;

  @override
  void initState() {
    super.initState();
    amountCtl.addListener(() { if (d.amountStr != amountCtl.text) setState(() => d.amountStr = amountCtl.text); });
  }

  @override
  void dispose() { amountCtl.dispose(); noteCtl.dispose(); dayCtl.dispose(); totalCtl.dispose(); super.dispose(); }

  void _save() {
    d.note = noteCtl.text.trim();
    d.day = (int.tryParse(dayCtl.text.trim()) ?? 1).clamp(1, 31);
    d.totalStr = totalCtl.text.trim();
    final err = widget.app.saveRec(d);
    if (err != null) { setState(() => error = err); return; }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final isExp = d.type == 'expense';
    final col = isExp ? c.exp : c.inc;
    final persons = [for (final p in (db.settings['persons'] as List?) ?? const []) strOf(p)];
    final methods = [for (final m in (db.settings['methods'] as List?) ?? const []) strOf(m)];
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _head(context, '${d.id != null ? 'Αλλαγή πάγιου ' : 'Νέο πάγιο '}${isExp ? 'εξόδου' : 'εσόδου'}', col,
          [IconButton(tooltip: 'Κλείσιμο (Esc)', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded))]),
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _label(context, 'Πόσα χρήματα κάθε φορά;'),
            AmountField(ctl: amountCtl, autofocus: true, hint: '0,00', onSubmit: _save),
            calcHint(context, d.amountStr),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: d.variable,
              onChanged: (v) => setState(() => d.variable = v == true),
              title: const Text('Το ποσό αλλάζει κάθε φορά (π.χ. ΔΕΗ). Θα ρωτάει πόσο ήταν όταν πατάτε «✓ Έγινε».'),
            ),
            _label(context, 'Για τι;'),
            CatGrid(cats: db.formCats(d.type, d.categoryId), sel: d.categoryId, color: col, onSelect: (id) => setState(() { d.categoryId = id; error = ''; })),
            _label(context, 'Σημείωση (προαιρετικά)'),
            TextField(controller: noteCtl, decoration: const InputDecoration(hintText: 'π.χ. δόση δανείου')),
            _label(context, 'Πόσο συχνά;'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (n, l) in [(1, 'Κάθε μήνα'), (2, 'Κάθε 2 μήνες'), (3, 'Κάθε 3 μήνες'), (6, 'Κάθε 6 μήνες'), (12, 'Μία φορά τον χρόνο')])
                HfChip(l, sel: d.every == n, onTap: () => setState(() => d.every = n)),
            ]),
            Wrap(spacing: 24, runSpacing: 4, children: [
              SizedBox(
                width: 200,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _label(context, 'Ποια μέρα του μήνα;'),
                  TextField(controller: dayCtl, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)]),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _label(context, 'Από ποιον μήνα;'),
                OutlinedButton(onPressed: () async { final m = await pickMonth(context, d.from, title: 'Από ποιον μήνα;'); if (m != null) setState(() => d.from = m); },
                    child: Text(RegExp(r'^\d{4}-\d{2}$').hasMatch(d.from) ? ymLabel(d.from) : 'Διαλέξτε…')),
              ]),
            ]),
            _label(context, 'Τελειώνει; Τελευταίος μήνας (αν έχει τέλος)'),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              OutlinedButton(onPressed: () async { final m = await pickMonth(context, d.until.isEmpty ? d.from : d.until, title: 'Τελευταίος μήνας'); if (m != null) setState(() => d.until = m); },
                  child: Text(d.until.isEmpty ? 'Χωρίς τέλος · διαλέξτε…' : ymLabel(d.until))),
              if (d.until.isNotEmpty) TextButton(onPressed: () => setState(() { d.until = ''; totalCtl.text = ''; }), child: const Text('✕ Χωρίς τέλος')),
            ]),
            _label(context, 'Αν είναι δόσεις: πόσες όλες μαζί;'),
            SizedBox(width: 200, child: TextField(controller: totalCtl, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)], decoration: const InputDecoration(hintText: '—'))),
            _hint(context, 'Τότε φαίνεται «δόση 80 από 100».'),
            if (persons.isNotEmpty) ...[
              _label(context, 'Ποιος;'),
              Wrap(spacing: 8, runSpacing: 8, children: [for (final p in ['', ...persons]) HfChip(p.isEmpty ? 'Όλοι / —' : p, sel: d.person == p, onTap: () => setState(() => d.person = p))]),
            ],
            _label(context, 'Πώς;'),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final m in ['', ...methods]) HfChip(m.isEmpty ? '—' : m, sel: d.method == m, onTap: () => setState(() => d.method = m))]),
            AccPicker(db: db, type: d.type, sel: d.accountId, onSelect: (v) => setState(() => d.accountId = v)),
            if (error.isNotEmpty) _errorBox(context, error),
          ]),
        ),
      ),
      _foot(context, [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Ακύρωση')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: col, padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15)), onPressed: _save, child: const Text('✓ Αποθήκευση')),
      ]),
    ]);
  }
}

Widget _foot(BuildContext context, List<Widget> children) => Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: context.hf.line))),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: children),
    );

// ======================= δική μου υπενθύμιση =======================
Future<void> openNoteDialog(BuildContext context, AppState app, [String? id]) {
  final n = id == null ? null : app.db!.notes.where((x) => x['id'] == id).firstOrNull;
  return showHfDialog<void>(context, (ctx) => NoteForm(app: app, note: n), maxWidth: 560);
}

class NoteForm extends StatefulWidget {
  const NoteForm({super.key, required this.app, this.note});
  final AppState app;
  final J? note;
  @override
  State<NoteForm> createState() => _NoteFormState();
}

class _NoteFormState extends State<NoteForm> {
  late final textCtl = TextEditingController(text: strOf(widget.note?['text']));
  late final amtCtl = TextEditingController(text: truthy(widget.note?['amount']) ? jsNum(widget.note!['amount']).replaceAll('.', ',') : '');
  late String date = strOf(widget.note?['date']).isEmpty ? todayStr() : strOf(widget.note!['date']);
  String error = '';

  @override
  void dispose() { textCtl.dispose(); amtCtl.dispose(); super.dispose(); }

  void _save() {
    final err = widget.app.saveNote(widget.note?['id'] as String?, textCtl.text, date, amtCtl.text);
    if (err != null) { setState(() => error = err); return; }
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    if (!await confirmBox(context, 'Να σβηστεί η υπενθύμιση;', ok: 'Διαγραφή', danger: true)) return;
    widget.app.deleteNote(strOf(widget.note!['id']));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final n = widget.note;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _head(context, n != null ? '✎ Υπενθύμιση' : '🔔 Νέα υπενθύμιση', c.brand, [IconButton(tooltip: 'Κλείσιμο (Esc)', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded))]),
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _label(context, 'Τι να θυμηθώ;'),
            TextField(controller: textCtl, autofocus: true, decoration: const InputDecoration(hintText: 'π.χ. να πάρω τον λογιστή, να πληρώσω την ασφάλεια'), onSubmitted: (_) => _save()),
            Wrap(spacing: 24, runSpacing: 4, children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _label(context, 'Πότε;'),
                OutlinedButton(onPressed: () async { final d = await pickDay(context, date); if (d != null) setState(() => date = d); }, child: Text('📅 ${shortDate(date)}')),
              ]),
              SizedBox(
                width: 200,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _label(context, 'Ποσό (αν υπάρχει)'),
                  AmountField(ctl: amtCtl, big: false, hint: '—', onSubmit: _save),
                ]),
              ),
            ]),
            _hint(context, 'Θα φαίνεται στο «Να θυμηθώ» από 7 μέρες πριν, και στο Ημερολόγιο.'),
            if (error.isNotEmpty) _errorBox(context, error),
          ]),
        ),
      ),
      _foot(context, [
        n != null
            ? TextButton.icon(onPressed: _delete, style: TextButton.styleFrom(foregroundColor: c.exp), icon: const Icon(Icons.delete_outline_rounded), label: const Text('Διαγραφή'))
            : TextButton(onPressed: () => Navigator.pop(context), child: const Text('Ακύρωση')),
        FilledButton(style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15)), onPressed: _save, child: const Text('✓ Αποθήκευση')),
      ]),
    ]);
  }
}

// ======================= για τα υπόλοιπα παράθυρα (forms3.dart) =======================
Widget fLabel(BuildContext context, String text) => _label(context, text);
Widget fHint(BuildContext context, String text, {Color? color}) => _hint(context, text, color: color);
Widget fError(BuildContext context, String err) => _errorBox(context, err);

/// Γενικό παράθυρο: τίτλος, περιεχόμενο που κυλάει, «Αποθήκευση» (με μήνυμα λάθους) και προαιρετικά «Διαγραφή»
class FormShell extends StatefulWidget {
  const FormShell({super.key, required this.title, required this.body, this.onSave, this.onDelete, this.color, this.saveLabel = '✓ Αποθήκευση', this.controllers = const []});
  final String title, saveLabel;
  final List<Widget> Function(BuildContext context, StateSetter set) body;
  /// Επιστρέφει μήνυμα λάθους ή null (τότε κλείνει)
  final FutureOr<String?> Function()? onSave;
  final Future<bool> Function()? onDelete;
  final Color? color;
  final List<TextEditingController> controllers;
  @override
  State<FormShell> createState() => _FormShellState();
}

class _FormShellState extends State<FormShell> {
  String error = '';
  @override
  void dispose() { for (final c in widget.controllers) { c.dispose(); } super.dispose(); }

  Future<void> _save() async {
    final err = await widget.onSave!();
    if (!mounted) return;
    if (err != null) { setState(() => error = err); return; }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final col = widget.color ?? c.brand;
    return CallbackShortcuts(
      bindings: {if (widget.onSave != null) const SingleActivator(LogicalKeyboardKey.enter, control: true): _save},
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _head(context, widget.title, col, [IconButton(tooltip: 'Κλείσιμο (Esc)', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded))]),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ...widget.body(context, (fn) => setState(() { fn(); error = ''; })),
              if (error.isNotEmpty) _errorBox(context, error),
            ]),
          ),
        ),
        _foot(context, [
          widget.onDelete != null
              ? TextButton.icon(
                  onPressed: () async { if (await widget.onDelete!() && context.mounted) Navigator.pop(context); },
                  style: TextButton.styleFrom(foregroundColor: c.exp),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Διαγραφή'))
              : TextButton(onPressed: () => Navigator.pop(context), child: Text(widget.onSave == null ? 'Κλείσιμο' : 'Ακύρωση')),
          if (widget.onSave != null)
            FilledButton(style: FilledButton.styleFrom(backgroundColor: col, padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15)), onPressed: _save, child: Text(widget.saveLabel)),
        ]),
      ]),
    );
  }
}
