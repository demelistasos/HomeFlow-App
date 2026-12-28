// HomeFlow · Σελίδα «Ο μήνας» (αντίστοιχο του pages/home.js)
import 'package:flutter/material.dart';
import '../exports.dart';

import '../../app/state.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../data/model.dart';
import '../../data/reminders.dart';
import '../../data/tx.dart';
import '../forms3.dart';
import '../activity_dialog.dart';
import '../theme.dart';
import '../widgets.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    final year = app.year, month = app.month;
    final exp = db.txIn(year, month, type: 'expense');
    final inc = db.txIn(year, month, type: 'income');
    final plannedTx = db.txIn(year, month, planned: true)
      ..sort((a, b) { final t = strOf(a['type']).compareTo(strOf(b['type'])); return t != 0 ? t : numOf(b['amount']).compareTo(numOf(a['amount'])); });
    final tE = db.sum(exp), tI = db.sum(inc), bal = round2(tI - tE);
    double ytdE = 0, ytdI = 0;
    for (final t in db.transactions) {
      if (yOf(t) == year && mOf(t) <= month && t['planned'] != true) { if (t['type'] == 'expense') { ytdE += numOf(t['amount']); } else { ytdI += numOf(t['amount']); } }
    }
    final isCurrent = year == now.year && month == now.month;
    final hr = now.hour;
    final hello = hr < 12 ? 'Καλημέρα' : hr < 18 ? 'Καλό απόγευμα' : 'Καλησπέρα';
    final persons = (db.settings['persons'] as List?) ?? const [];
    final who = persons.isNotEmpty ? strOf(persons.first) : '';
    final voc = db.settings['callMe'] != null
        ? strOf(db.settings['callMe'])
        : who.replaceFirst(RegExp(r'ος$'), 'ο').replaceFirst(RegExp(r'ης$'), 'η').replaceFirst(RegExp(r'ας$'), 'α');
    final msg = tI == 0 && tE == 0
        ? (isCurrent ? 'Δεν υπάρχουν ακόμα κινήσεις αυτόν τον μήνα.' : 'Δεν υπάρχουν κινήσεις αυτόν τον μήνα.')
        : bal < 0
            ? 'Τα έξοδα ξεπερνούν τα έσοδα του μήνα.'
            : 'Τα έσοδα καλύπτουν τα έξοδα του μήνα.';
    final s0 = ymOf(year, month);
    final remAll = isCurrent ? db.reminders(backup: app.backup) : <Reminder>[];
    final rentTs = db.tenants.where((t) => db.tenantActiveIn(t, s0)).toList();
    final rentOpenTs = rentTs.where((t) => db.tenantRent(t, s0) != 0 && db.tenantMonthStatus(t, s0).cls != 'ok').toList();
    final attn = [...remAll.where((r) => r.cls == 'late'), ...remAll.where((r) => r.cls != 'late')].take(3).toList();
    final mName = months[month - 1];

    final onDark = c.solid ? Hf.darkTheme.solidify() : Hf.darkTheme;
    final balanceCard = Theme(
     data: Theme.of(context).copyWith(extensions: [onDark]),
     child: Builder(builder: (context) {
      final c = context.hf;
      return DefaultTextStyle.merge(
       style: TextStyle(color: c.ink),
       child: Panel(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: c.solid
            ? [bal < 0 ? const Color(0xFF3B2142) : const Color(0xFF262A55), const Color(0xFF12142B)]
            : [bal < 0 ? const Color(0xEB3B2142) : const Color(0xEB262A55), const Color(0xEB12142B)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Υπόλοιπο ${monthsGen[month - 1]}', style: TextStyle(color: c.ink2, fontWeight: FontWeight.w600)),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
            child: Text(bal < 0 ? '−${eur(-bal)}' : eur(bal), style: TextStyle(fontSize: 44, fontWeight: FontWeight.w800, color: bal < 0 ? c.exp : c.inc, letterSpacing: -1))),
        Text(msg, style: TextStyle(color: c.ink2)),
        const SizedBox(height: 14),
        Wrap(spacing: 28, runSpacing: 10, children: [
          _flow(context, 'Έσοδα', tI, ytdI, c.inc),
          _flow(context, 'Έξοδα', tE, ytdE, c.exp),
        ]),
        if (tI != 0 || tE != 0) ...[
          const SizedBox(height: 12),
          Sheen(
            radius: 8,
            child: SizedBox(height: 10, child: Row(children: [
              Expanded(flex: (tI / (tI > tE ? tI : tE) * 1000).round().clamp(1, 1000), child: Container(color: c.inc)),
              const SizedBox(width: 3),
              Expanded(flex: (tE / (tI > tE ? tI : tE) * 1000).round().clamp(1, 1000), child: Container(color: c.exp)),
            ])),
          ),
        ],
        _compareLine(context, db, year, month, tE, ytdE),
      ]),
    ));
     }),
    );

    final attnCard = Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(attn.isNotEmpty || rentOpenTs.isNotEmpty ? 'Εκκρεμότητες' : 'Χωρίς εκκρεμότητες', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        if (rentOpenTs.isNotEmpty)
          _attnRow(context, '🔑', '<b>${rentOpenTs.length == 1 ? '1 ενοίκιο' : '${rentOpenTs.length} ενοίκια'}</b> σε εκκρεμότητα',
              rentOpenTs.map((t) => strOf(t['name'])).join(', '), false, () => app.setTab('home', 'rent')),
        for (final r in attn) _attnRow(context, r.icon, r.text, r.sub, r.cls == 'late', () => app.setTab('home', 'remind')),
        if (attn.isEmpty && rentOpenTs.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text('✓  ${isCurrent ? 'Δεν υπάρχουν υπενθυμίσεις.' : 'Δεν υπάρχουν εκκρεμότητες για αυτόν τον μήνα.'}', style: TextStyle(color: c.inc, fontWeight: FontWeight.w600))),
        if (remAll.length > attn.length)
          Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => app.setTab('home', 'remind'), child: Text('Όλες οι υπενθυμίσεις (${remAll.length}) →'))),
        if (plannedTx.isNotEmpty)
          _attnRow(context, '📌', '<b>${plannedTx.length}</b> προγραμματισμέν${plannedTx.length == 1 ? 'ο' : 'α'} για τον μήνα', '', false, () => app.setTab('home', 'planned')),
      ]),
    );

    // καρτέλες
    final rentOpen = rentTs.where((t) => db.tenantMonthStatus(t, s0).cls != 'ok').length;
    final items = [
      const TabItem('spent', 'Ανάλυση εξόδων', icon: '📊'),
      if (isCurrent) TabItem('remind', 'Υπενθυμίσεις', icon: '🔔', count: remAll.length, alert: remAll.any((r) => r.cls == 'late')),
      if (rentTs.isNotEmpty) TabItem('rent', 'Ενοίκια', icon: '🔑', count: rentOpen, alert: rentOpen > 0),
      TabItem('planned', 'Προγραμματισμένα', icon: '📌', count: plannedTx.length),
      const TabItem('cal', 'Ημερολόγιο', icon: '🗓️'),
      const TabItem('recent', 'Τελευταίες', icon: '🕘'),
    ];
    final cur = items.any((i) => i.k == app.tabs['home']) ? app.tabs['home']! : 'spent';
    final Widget body = switch (cur) {
      'remind' => _remindPanel(context, remAll),
      'rent' => _rentPanel(context, db, rentTs, s0),
      'planned' => _plannedPanel(context, db, plannedTx),
      'cal' => CalendarPanel(app: app, year: year, month: month),
      'recent' => _recentPanel(context, db, [...exp, ...inc]),
      _ => _spentPanel(context, db, exp, tE, year),
    };

    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      // ---------- πάνω μέρος ----------
      Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 12, runSpacing: 8, alignment: WrapAlignment.spaceBetween, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(isCurrent ? '$hello${voc.isNotEmpty ? ', $voc' : ''}' : 'Προηγούμενος μήνας', style: TextStyle(color: c.ink3, fontWeight: FontWeight.w700, fontSize: 15)),
          Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(tooltip: 'Προηγούμενος μήνας', onPressed: app.monthPrev, icon: const Icon(Icons.chevron_left_rounded, size: 30)),
            // ο μήνας μικραίνει όσο χρειάζεται για να χωρά (στο κινητό με πολύ μεγάλα γράμματα)
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: mName, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -.5)),
                  TextSpan(text: ' $year', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w400, color: c.ink3)),
                ])),
              ),
            ),
            IconButton(tooltip: 'Επόμενος μήνας', onPressed: app.monthNext, icon: const Icon(Icons.chevron_right_rounded, size: 30)),
          ]),
        ]),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (!isCurrent) smallBtn(context, '↩ Σήμερα', app.monthToday, primary: true),
          smallBtn(context, '📄 PDF μήνα', () => exportMonthPdf(app)),
          smallBtn(context, '📊 Excel', () => exportSummary(app)),
        ]),
      ]),
      const SizedBox(height: 12),
      if (app.sync case final sync? when sync.news.isNotEmpty) NewsStrip(app: app, sync: sync),
      LayoutBuilder(builder: (ctx, bc) => bc.maxWidth >= 820
          ? IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(flex: 3, child: balanceCard), const SizedBox(width: 14), Expanded(flex: 2, child: attnCard)]))
          : Column(children: [balanceCard, attnCard])),
      HfTabs(items: items, current: cur, onSelect: (k) => app.setTab('home', k)),
      body,
    ]);
  }

  Widget _flow(BuildContext context, String label, double v, double ytd, Color col) {
    final c = context.hf;
    return Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(margin: const EdgeInsets.only(top: 6, right: 8), width: 10, height: 10, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: c.ink3, fontWeight: FontWeight.w600)),
        Text(eur(v), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        Text.rich(TextSpan(text: 'φέτος ', children: [TextSpan(text: eur0(ytd), style: const TextStyle(fontWeight: FontWeight.w800))]), style: TextStyle(color: c.ink3, fontSize: 14)),
      ]),
    ]);
  }

  /// «Έξοδα Δεκεμβρίου 2025: …» (compare.js)
  Widget _compareLine(BuildContext context, Db db, int year, int month, double tE, double ytdE) {
    final c = context.hf;
    final arr = db.monthlyExpensesFor(year - 1);
    final ly = arr != null && arr[month - 1] != 0 ? arr[month - 1] : null;
    final lyYtd = arr != null ? arr.take(month).fold<double>(0, (a, b) => a + b) : 0.0;
    if (ly == null && lyYtd == 0) return const SizedBox.shrink();
    int? pct(double n, double? b) => b == null || b == 0 ? null : jsRound((n - b) / b * 100);
    InlineSpan chip(int? p) => p == null
        ? const TextSpan()
        : TextSpan(text: p > 0 ? '▲ +$p%' : '▼ −${p.abs()}%', style: TextStyle(fontWeight: FontWeight.w800, color: p > 0 ? c.exp : c.inc));
    const b = TextStyle(fontWeight: FontWeight.w800);
    if (isPhone(context)) {
      Widget row(String label, double last, int? p) => SizedBox(
            width: double.infinity,
            child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 10, children: [
              Text(label, style: TextStyle(color: c.ink, fontSize: 14, fontWeight: FontWeight.w600)),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text('πέρσι ${eur0(last)}', style: TextStyle(color: c.ink2, fontSize: 14)),
                if (p != null)
                  Container(
                    constraints: const BoxConstraints(minWidth: 64),
                    alignment: Alignment.centerRight,
                    child: Text.rich(chip(p), style: const TextStyle(fontSize: 14)),
                  ),
              ]),
            ]),
          );
      // ίδιοι μήνες και στα δύο έτη: ολόκληρο έτος μόνο τον Δεκέμβριο· τον Ιανουάριο είναι ίδιο με τον μήνα
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Έξοδα σε σχέση με πέρσι', style: TextStyle(color: c.ink3, fontSize: 13)),
          const SizedBox(height: 4),
          if (ly != null) row(months[month - 1], ly, tE != 0 ? pct(tE, ly) : null),
          if (lyYtd != 0 && month > 1) ...[
            const SizedBox(height: 4),
            row(month == 12 ? 'Όλο το έτος' : '${monthsShort[0]}–${monthsShort[month - 1]}', lyYtd, pct(ytdE, lyYtd)),
          ],
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text.rich(TextSpan(style: TextStyle(color: c.ink2, fontSize: 14), children: [
        gSpan('📆 Έξοδα ${monthsGen[month - 1]} ${year - 1}: '),
        TextSpan(text: eur(ly ?? 0), style: b),
        if (tE != 0) ...[const TextSpan(text: ' · φέτος '), chip(pct(tE, ly))],
        if (lyYtd != 0) ...[
          TextSpan(text: '  ·  Ιανουάριος–${months[month - 1]} ${year - 1}: '),
          TextSpan(text: eur0(lyYtd), style: b),
          const TextSpan(text: ', φέτος '),
          TextSpan(text: eur0(ytdE), style: b),
          const TextSpan(text: ' '),
          chip(pct(ytdE, lyYtd)),
        ],
      ])),
    );
  }

  Widget _attnRow(BuildContext context, String icon, String text, String sub, bool late, VoidCallback onTap) {
    final c = context.hf;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: late ? c.expSoft : c.soft, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          IconTile(icon, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              BoldText(text, style: TextStyle(color: c.ink, fontSize: 15)),
              if (sub.isNotEmpty) Text(sub, style: TextStyle(color: late ? c.exp : c.ink3, fontSize: 13)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: c.ink3),
        ]),
      ),
    );
  }

  // ---------- Πού πήγαν ----------
  Widget _spentPanel(BuildContext context, Db db, List<J> exp, double tE, int year) {
    final c = context.hf;
    final byCat = <String, double>{};
    for (final t in exp) { byCat[strOf(t['categoryId'])] = (byCat[strOf(t['categoryId'])] ?? 0) + numOf(t['amount']); }
    final rows = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final max = rows.isEmpty ? 1.0 : rows.first.value;
    return Panel(
      title: 'Ανάλυση εξόδων',
      child: rows.isEmpty
          ? const EmptyNote('Δεν υπάρχουν έξοδα αυτόν τον μήνα ακόμα.')
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Πατήστε μια κατηγορία για να δείτε τις κινήσεις της.', style: TextStyle(color: c.ink3, fontSize: 14)),
              const SizedBox(height: 6),
              for (final e in rows)
                () {
                  final cat = db.catById(e.key) ?? const <String, dynamic>{};
                  final pct = tE != 0 ? jsRound(e.value / tE * 100) : 0;
                  final ly = db.catLastYearAvg(e.key, year);
                  final up = ly != null && e.value > ly * 1.25;
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => app.openList(year: year, month: app.month, cat: e.key),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                      child: Row(children: [
                        SizedBox(width: 36, child: Text(strOf(cat['icon']).isEmpty ? '❔' : strOf(cat['icon']), style: const TextStyle(fontSize: 22))),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text.rich(TextSpan(children: [
                              TextSpan(text: strOf(cat['name']), style: const TextStyle(fontWeight: FontWeight.w700)),
                              if (ly != null) TextSpan(text: '  πέρσι ≈ ${eur0(ly)} τον μήνα${up ? ' ▲' : ''}', style: TextStyle(fontSize: 13, color: up ? c.exp : c.ink3)),
                            ])),
                            const SizedBox(height: 5),
                            Sheen(
                              child: LinearProgressIndicator(value: (e.value / max).clamp(.02, 1), minHeight: 9, backgroundColor: c.track, color: _hex(strOf(cat['color']), c.ink3)),
                            ),
                          ]),
                        ),
                        const SizedBox(width: 12),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(eur(e.value), style: const TextStyle(fontWeight: FontWeight.w800)),
                          Text('$pct%', style: TextStyle(fontSize: 13, color: c.ink3)),
                        ]),
                      ]),
                    ),
                  );
                }(),
            ]),
    );
  }

  // ---------- Υπενθυμίσεις ----------
  Widget _remindPanel(BuildContext context, List<Reminder> rem) {
    final c = context.hf;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(alignment: Alignment.centerRight, child: Padding(padding: const EdgeInsets.only(bottom: 10), child: smallBtn(context, '+ Νέα υπενθύμιση', () => app.hooks?.openNote(), primary: true))),
      rem.isEmpty
          ? const Panel(child: EmptyNote('Δεν υπάρχουν υπενθυμίσεις ✓'))
          : Panel(
              title: '🔔 Υπενθυμίσεις',
              child: Column(children: [
                for (final r in rem)
                  RowItem(icon: r.icon, title: BoldText(r.text), sub: r.sub, subColor: r.cls == 'late' ? c.exp : null,
                      actions: [for (final a in r.acts) smallBtn(context, a.label, () => _act(context, a), primary: a.primary)]),
              ]),
            ),
    ]);
  }

  // ---------- Ενοίκια του μήνα ----------
  Widget _rentPanel(BuildContext context, Db db, List<J> ts, String s) {
    final c = context.hf;
    if (ts.isEmpty) return const SizedBox.shrink();
    return Panel(
      title: '🔑 Ενοίκια του μήνα',
      child: Column(children: [
        for (final t in ts)
          () {
            final st = db.tenantMonthStatus(t, s);
            final (bg, fg) = switch (st.cls) { 'ok' => (c.incSoft, c.inc), 'part' => (c.warnSoft, c.warn), 'late' => (c.expSoft, c.exp), _ => (c.soft, c.ink2) };
            return RowItem(
              icon: '🏠',
              title: Text(strOf(t['name']), style: const TextStyle(fontWeight: FontWeight.w700)),
              sub: '${strOf(t['property'])}${strOf(t['property']).isNotEmpty ? ' · ' : ''}${eur(st.due)}/μήνα',
              actions: [
                Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
                    child: Text(st.text, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 14))),
                smallBtn(context, 'Καρτέλα', () => app.openTenant(strOf(t['id']))),
                if (st.cls != 'ok') smallBtn(context, '💶 Πληρωμή', () => payTenant(app, t), primary: true, color: c.inc),
              ],
            );
          }(),
      ]),
    );
  }

  // ---------- Προγραμματισμένα ----------
  Widget _plannedPanel(BuildContext context, Db db, List<J> list) {
    final c = context.hf;
    if (list.isEmpty) return const Panel(child: EmptyNote('Δεν υπάρχουν προγραμματισμένα αυτόν τον μήνα.'));
    return Panel(
      title: '📌 Προγραμματισμένα',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Αναμενόμενες πληρωμές και εισπράξεις. Πατήστε «Καταχώρηση» όταν πραγματοποιηθούν.', style: TextStyle(color: c.ink3, fontSize: 14)),
        for (final t in list)
          () {
            final rec = db.recurring.where((r) => r['id'] == t['recurringId']).firstOrNull;
            final income = t['type'] == 'income';
            return RowItem(
              icon: db.catIcon(t['categoryId']),
              title: Text.rich(TextSpan(children: [
                TextSpan(text: db.catName(t['categoryId']), style: const TextStyle(fontWeight: FontWeight.w700)),
                if (truthy(t['recurringId'])) TextSpan(text: '  🔁 πάγιο', style: TextStyle(fontSize: 13, color: c.ink3)),
              ])),
              sub: strOf(t['note']),
              amount: '${income ? '+' : '−'} ${rec?['variable'] == true ? '≈ ' : ''}${eur(numOf(t['amount']))}',
              amountColor: income ? c.inc : c.exp,
              actions: [
                smallBtn(context, '✎ Αλλαγή', () => app.hooks?.openTx('', id: strOf(t['id']))),
                smallBtn(context, '✓ Καταχώρηση', () => _confirm(context, strOf(t['id'])), primary: true),
              ],
            );
          }(),
      ]),
    );
  }

  // ---------- Τελευταίες ----------
  Widget _recentPanel(BuildContext context, Db db, List<J> all) {
    final recent = all..sort((a, b) { final x = strOf(b['created']).compareTo(strOf(a['created'])); return x != 0 ? x : strOf(b['date']).compareTo(strOf(a['date'])); });
    return Panel(
      title: 'Τελευταίες καταχωρήσεις',
      child: recent.isEmpty
          ? const EmptyNote('Δεν υπάρχουν ακόμα κινήσεις. Πατήστε «Νέο έξοδο».')
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final t in recent.take(8)) TxRow(db: db, t: t, onTap: () => app.hooks?.openTx('', id: strOf(t['id']))),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () => app.openList(year: app.year, month: app.month), child: const Text('Όλες οι κινήσεις του μήνα →')),
            ]),
    );
  }

  void _act(BuildContext context, Act a) {
    if (a.action == 'confirm-planned') { _confirm(context, a.args['id'] as String); return; }
    app.run(a);
  }

  Future<void> _confirm(BuildContext context, String id) async {
    if (!app.needsAmount(id)) return app.confirmPlanned(id);
    final db = app.db!;
    final t = db.transactions.firstWhere((x) => x['id'] == id);
    final rec = db.recurring.firstWhere((r) => r['id'] == t['recurringId']);
    final ctl = TextEditingController(text: numFmt(numOf(t['amount'])).replaceAll('.', ''));
    String? err;
    final v = await showDialog<double>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        void ok() {
          final a = parseAmount(ctl.text);
          if (a == null || a.isNaN || a <= 0) { set(() => err = 'Γράψτε το ποσό.'); return; }
          Navigator.pop(ctx, a);
        }
        return AlertDialog(
          title: Text('${db.catIcon(t['categoryId'])} ${db.catName(t['categoryId'])}: ακριβές ποσό'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(controller: ctl, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                decoration: InputDecoration(labelText: 'Ποσό', errorText: err, suffixText: '€'), onSubmitted: (_) => ok()),
            const SizedBox(height: 8),
            Text('Το ${strOf(rec['note']).isEmpty ? 'ποσό' : rec['note']} έχει μεταβλητό ποσό. Γράψτε το ποσό του λογαριασμού.'),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Ακύρωση')), FilledButton(onPressed: ok, child: const Text('Αποθήκευση'))],
        );
      }),
    );
    if (v != null) app.confirmPlanned(id, amount: v);
  }
}

Color _hex(String s, Color fallback) {
  final h = s.replaceFirst('#', '');
  if (h.length != 6) return fallback;
  final v = int.tryParse(h, radix: 16);
  return v == null ? fallback : Color(0xFF000000 | v);
}

/// Γραμμή κίνησης (txRow)
class TxRow extends StatelessWidget {
  const TxRow({super.key, required this.db, required this.t, this.onTap});
  final Db db;
  final J t;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final income = t['type'] == 'income';
    final tn = truthy(t['tenantId']) ? db.tenantById(t['tenantId']) : null;
    final sub = [dateLabel(t), if (tn != null) '🔑 ${tn['name']}', strOf(t['person']), strOf(t['method']), db.refundText(t), if ((t['attachments'] as List?)?.isNotEmpty ?? false) '📎']
        .where((x) => x.isNotEmpty).join(' · ');
    return RowItem(
      onTap: onTap,
      icon: db.catIcon(t['categoryId']),
      title: Text.rich(TextSpan(children: [
        TextSpan(text: db.catName(t['categoryId']), style: const TextStyle(fontWeight: FontWeight.w700)),
        if (truthy(t['note'])) TextSpan(text: ' — ${t['note']}', style: TextStyle(color: c.ink3)),
        if (t['planned'] == true) TextSpan(text: '  προγραμματισμένο', style: TextStyle(fontSize: 12, color: c.brand, fontWeight: FontWeight.w700)),
      ])),
      sub: sub,
      amount: '${income ? '+' : '−'} ${eur(numOf(t['amount']))}',
      amountColor: income ? c.inc : c.exp,
    );
  }
}

/// Ημερολόγιο πληρωμών: πλέγμα μήνα σε φαρδιά οθόνη, λίστα ημερών σε στενή
class CalendarPanel extends StatelessWidget {
  const CalendarPanel({super.key, required this.app, required this.year, required this.month});
  final AppState app;
  final int year, month;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    final ev = db.calEvents(year, month);
    final s = ymOf(year, month), td = todayStr();
    double outE = 0, inE = 0;
    for (final l in ev.values) {
      for (final e in l) { if (e.amt != 0 && e.cls != 'ok') { if (e.type == 'income') { inE += e.amt; } else { outE += e.amt; } } }
    }
    Color clsColor(String cls) => switch (cls) { 'ok' => c.inc, 'late' => c.exp, _ => c.warn };
    Color clsBg(String cls) => switch (cls) { 'ok' => c.incSoft, 'late' => c.expSoft, _ => c.warnSoft };
    final days = lastDay(s);
    final lead = (DateTime(year, month, 1).weekday + 6) % 7; // Δευτέρα πρώτη

    Widget grid() {
      final cells = <Widget>[
        for (final w in ['Δευ', 'Τρί', 'Τετ', 'Πέμ', 'Παρ', 'Σάβ', 'Κυρ']) Center(child: Text(w, style: TextStyle(fontWeight: FontWeight.w700, color: c.ink3))),
        for (var i = 0; i < lead; i++) const SizedBox.shrink(),
        for (var d = 1; d <= days; d++)
          () {
            final list = ev[d] ?? const <CalEvent>[];
            final isToday = '$s-${pad(d)}' == td;
            return InkWell(
              onTap: list.isEmpty ? null : () => _dayDialog(context, d, list),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: list.isNotEmpty ? c.soft : null,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isToday ? c.brand : c.line, width: isToday ? 2 : 1),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$d', style: TextStyle(fontWeight: FontWeight.w800, color: isToday ? c.brand : c.ink2)),
                  for (final e in list.take(3))
                    Container(
                      margin: const EdgeInsets.only(top: 2),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(color: clsBg(e.cls), borderRadius: BorderRadius.circular(6)),
                      child: GText('${e.icon} ${e.text}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: clsColor(e.cls), fontWeight: FontWeight.w600)),
                    ),
                  if (list.length > 3) Text('+ ${list.length - 3} ακόμα', style: TextStyle(fontSize: 11, color: c.ink3)),
                ]),
              ),
            );
          }(),
      ];
      return GridView.count(crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 5, crossAxisSpacing: 5, childAspectRatio: 1.05, children: cells);
    }

    Widget dayList() {
      final daysWith = ev.keys.toList()..sort();
      if (daysWith.isEmpty) return const EmptyNote('Δεν υπάρχουν πληρωμές αυτόν τον μήνα.');
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final d in daysWith) ...[
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 2),
            child: Text('${weekdays[jsWeekday(DateTime(year, month, d))]} $d ${months[month - 1]}${'$s-${pad(d)}' == td ? ' · σήμερα' : ''}',
                style: TextStyle(fontWeight: FontWeight.w800, color: '$s-${pad(d)}' == td ? c.brand : c.ink2)),
          ),
          for (final e in ev[d]!) _eventRow(context, e, clsColor),
        ],
      ]);
    }

    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text.rich(TextSpan(children: [
          gSpan('🗓️ Ημερολόγιο πληρωμών ', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          TextSpan(text: '${months[month - 1]} $year', style: TextStyle(fontSize: 18, color: c.ink3)),
        ])),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Πατήστε μια ημέρα για λεπτομέρειες.', style: TextStyle(color: c.ink3, fontSize: 14)),
          for (final (k, l) in [('late', 'έληξε'), ('wait', 'αναμένεται'), ('ok', 'έγινε')])
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: clsBg(k), borderRadius: BorderRadius.circular(8)),
                child: Text(l, style: TextStyle(fontSize: 13, color: clsColor(k), fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (ctx, bc) => bc.maxWidth >= 640 ? grid() : dayList()),
        const SizedBox(height: 10),
        Text.rich(TextSpan(style: TextStyle(color: c.ink2), children: [
          const TextSpan(text: 'Προς πληρωμή τον μήνα: '),
          TextSpan(text: eur(outE), style: TextStyle(fontWeight: FontWeight.w800, color: c.exp)),
          const TextSpan(text: ' · προς είσπραξη: '),
          TextSpan(text: eur(inE), style: TextStyle(fontWeight: FontWeight.w800, color: c.inc)),
        ])),
      ]),
    );
  }

  Widget _eventRow(BuildContext context, CalEvent e, Color Function(String) clsColor) => RowItem(
        icon: e.icon,
        title: Text(e.text, style: const TextStyle(fontWeight: FontWeight.w700)),
        sub: e.cls == 'late' ? 'εκπρόθεσμο' : e.cls == 'ok' ? '✓ έγινε' : 'αναμένεται',
        subColor: e.cls == 'wait' || e.cls == 'part' ? null : clsColor(e.cls),
        amount: e.amt != 0 ? eur(e.amt) : null,
        amountColor: e.type == 'income' ? context.hf.inc : context.hf.exp,
        actions: [if (e.act != null) smallBtn(context, e.act!.label, () { Navigator.of(context).maybePop(); _run(context, e.act!); }, primary: e.act!.primary)],
      );

  void _run(BuildContext context, Act a) {
    if (a.action == 'confirm-planned') {
      HomePage(app: app)._confirm(context, a.args['id'] as String);
    } else {
      app.run(a);
    }
  }

  void _dayDialog(BuildContext context, int d, List<CalEvent> list) {
    final dt = DateTime(year, month, d);
    final c = context.hf;
    Color clsColor(String cls) => switch (cls) { 'ok' => c.inc, 'late' => c.exp, _ => c.warn };
    showDialog<void>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => AlertDialog(
        title: GText('🗓️ ${weekdays[jsWeekday(dt)]} $d ${months[month - 1]}'),
        // τα κουμπιά χρησιμοποιούν το context της σελίδας: κλείνουν το παράθυρο και μετά κάνουν την ενέργεια
        content: SizedBox(width: 560, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [for (final e in list) _eventRow(context, e, clsColor)]))),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Κλείσιμο'))],
      ),
    );
  }
}
