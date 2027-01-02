// HomeFlow · Σελίδα «Χρήματα» (money.js, extras.js): λογαριασμοί, σύνολα, πίτα, πορεία
import 'package:flutter/material.dart';
import '../bank_dialog.dart';
import '../exports.dart';

import '../../app/state.dart';
import '../../core/format.dart';
import '../../data/currency.dart';
import '../../data/db.dart';
import '../../data/model.dart';
import '../../data/phase4.dart';
import '../../data/tx.dart';
import '../charts.dart';
import '../forms3.dart';
import '../theme.dart';
import '../widgets.dart';

class MoneyPage extends StatelessWidget {
  const MoneyPage({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    final accs = db.openAccounts, closed = db.closedAccounts;
    final head = pageHead(context, const Text('Λογαριασμοί'), [
      smallBtn(context, '+ Νέος λογαριασμός', () => openAccForm(context, app), primary: true),
      if (db.cashAccounts().isEmpty) smallBtn(context, '+ 💵 Μετρητά', () => newCashAccount(context, app)),
      smallBtn(context, '⬇ Από PDF τράπεζας', () => importBankPdf(context, app)),
      smallBtn(context, '📊 Excel', () => exportSummary(app)),
    ]);
    if (accs.isEmpty) {
      return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
        head,
        if (closed.isNotEmpty) _closedPanel(context, db, closed),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Συγκεντρωτική εικόνα για λογαριασμούς, προθεσμιακές και μετρητά.', style: TextStyle(fontSize: 18)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              smallBtn(context, '+ Λογαριασμός τράπεζας', () => openAccForm(context, app), primary: true),
              smallBtn(context, '+ 💵 Μετρητά (πορτοφόλι)', () => newCashAccount(context, app)),
            ]),
          ]),
        ),
      ]);
    }
    // μέλος που βλέπει μόνο ό,τι το αφορά: ούτε σύνολα ούτε υπόλοιπα
    if (accs.every(db.isLimited)) {
      return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
        pageHead(context, const Text('Λογαριασμοί'), [smallBtn(context, '+ 💵 Μετρητά', () => newCashAccount(context, app))]),
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final a in accs) _accRow(context, db, a)])),
      ]);
    }
    final t = db.moneyTotals(), t0 = db.moneyTotals('${now.year}-01-01');
    final lastUpd = (accs.map((a) => db.lastBal(a)?.date).whereType<String>().toList()..sort()).lastOrNull;
    final diffYear = t.all - t0.all;
    final phone = isPhone(context);
    final curs = db.usedCurrencies(), foreign = curs.any((x) => x != 'EUR');
    final groups = [
      for (final (k, label, icon) in accKinds)
        if (db.accountsOfKind(k).isNotEmpty) TabItem(k, shortKind(label), icon: icon, count: db.accountsOfKind(k).length),
    ];
    final items = [const TabItem('summary', 'Σύνοψη', icon: '📊'), ...groups, if (closed.isNotEmpty) TabItem('closed', 'Κλειστοί', icon: '🗄', count: closed.length)];
    final tab = items.any((i) => i.k == app.tabs['money']) ? app.tabs['money']! : 'summary';

    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      head,
      if (phone)
        TotalsCard(
          label: 'Σύνολο σε ευρώ',
          value: eur0(t.all),
          color: c.brand,
          note: t0.all != 0 ? '${diffYear >= 0 ? '+' : '−'}${eur0(diffYear.abs())} φέτος' : null,
          noteColor: diffYear < 0 ? c.exp : c.inc,
          // μόνο με ευρώ, το σύνολο τα λέει όλα
          parts: [
            if (foreign)
              for (final x in curs)
                x == 'EUR'
                    ? TotalsPart(label: 'Σε ευρώ', value: eur0(t.eur))
                    : TotalsPart(label: 'Σε ${currencyOf(x).name}', value: money0(t.by[x], x), sub: '${_rate(db, x)} ✎', tooltip: 'Αλλαγή ισοτιμίας', onTap: () => openRate(context, app, x)),
          ],
        )
      else
        Wrap(spacing: 12, children: [
        StatCard(
          label: 'Σύνολο σε ευρώ',
          value: eur0(t.all),
          color: c.brand,
          subWidget: t0.all != 0
              ? Text.rich(TextSpan(children: [
                  const TextSpan(text: 'Από 1 Ιανουαρίου: '),
                  TextSpan(text: '${diffYear >= 0 ? '+' : '−'}${eur0(diffYear.abs())}', style: TextStyle(fontWeight: FontWeight.w800, color: diffYear < 0 ? c.exp : c.inc)),
                ]), style: TextStyle(color: c.ink3, fontSize: 14))
              : null,
        ),
        if (foreign)
          for (final x in curs)
            x == 'EUR'
                ? StatCard(label: 'Σε ευρώ', value: eur0(t.eur))
                : StatCard(
                    label: 'Σε ${currencyOf(x).name}',
                    value: money0(t.by[x], x),
                    subWidget: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                      Text(_rate(db, x), style: TextStyle(color: c.ink3, fontSize: 14)),
                      TextButton(onPressed: () => openRate(context, app, x), child: const GText('✎ αλλαγή')),
                    ]),
                  ),
      ]),
      if (lastUpd != null && phone)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            Flexible(child: Text('Τελευταία ενημέρωση: ${shortDate(lastUpd)}', style: TextStyle(color: c.ink3, fontSize: 14))),
            IconButton(tooltip: 'Πώς λειτουργεί', onPressed: () => _howTo(context), icon: Icon(Icons.help_outline_rounded, size: 22, color: c.brand)),
          ]),
        )
      else if (lastUpd != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text('Τελευταία ενημέρωση υπολοίπου: ${shortDate(lastUpd)}. $_howToText',
              style: TextStyle(color: c.ink3, fontSize: 14)),
        ),
      HfTabs(items: items, current: tab, onSelect: (k) => app.setTab('money', k)),
      if (tab == 'summary') ..._summary(context, db),
      if (tab == 'closed') _closedPanel(context, db, closed),
      if (tab != 'summary' && tab != 'closed') _group(context, db, tab),
    ]);
  }

  String _rate(Db db, String cur) { final r = db.rateOf(cur); return r == null ? 'Χωρίς ισοτιμία: δεν μετράει στο σύνολο' : '1 € = ${rateStr(r)} ${curSym(cur)}'; }

  static const _howToText = 'Πατήστε έναν λογαριασμό για να δείτε τις κινήσεις του ή να καταχωρήσετε κατάθεση, ανάληψη ή μεταφορά. '
      'Όσα έσοδα και έξοδα έχουν λογαριασμό ενημερώνουν αυτόματα το υπόλοιπο.';

  void _howTo(BuildContext context) => showDialog<void>(
        context: context, animationStyle: motionStyle(context),
        builder: (ctx) => AlertDialog(
          title: const Text('Πώς λειτουργεί'),
          content: const Text(_howToText),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Εντάξει'))],
        ),
      );

  List<Widget> _summary(BuildContext context, Db db) {
    final c = context.hf;
    final zero = db.zeroAccounts();
    final pie = db.assetPie();
    final pts = db.moneyChartPts();
    final banks = db.byBank();
    final maxB = banks.isEmpty ? 1.0 : banks.map((e) => e.value).reduce((a, b) => a > b ? a : b);
    return [
      if (zero.isNotEmpty)
        Panel(
          color: c.brandSoft,
          padding: const EdgeInsets.all(14),
          child: Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(zero.length == 1 ? '1 λογαριασμός έχει υπόλοιπο 0 €.' : '${zero.length} λογαριασμοί έχουν υπόλοιπο 0 €.'),
            smallBtn(context, '🗄 Κλείσιμο λογαριασμών με 0 €', () => closeZeroAccounts(context, app)),
          ]),
        ),
      if (pie.total > 0)
        Panel(
          title: 'Κατανομή χρημάτων',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Σε ευρώ. Πατήστε ένα κομμάτι για να δείτε τους λογαριασμούς του.', style: TextStyle(color: c.ink3, fontSize: 14)),
            const SizedBox(height: 10),
            Wrap(spacing: 28, runSpacing: 16, crossAxisAlignment: WrapCrossAlignment.center, children: [
              DonutChart(parts: [for (final p in pie.parts) DonutPart(p.label, p.v, Color(p.color))], onTap: (i) => app.setTab('money', pie.parts[i].k)),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final p in stableSorted(pie.parts, (a, b) => b.v.compareTo(a.v)))
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => app.setTab('money', p.k),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
                        child: Row(children: [
                          Container(width: 12, height: 12, decoration: BoxDecoration(color: Color(p.color), shape: BoxShape.circle)),
                          const SizedBox(width: 10),
                          Expanded(child: Text('${p.icon} ${p.label}')),
                          Text(eur0(p.v), style: const TextStyle(fontWeight: FontWeight.w800)),
                          SizedBox(width: 48, child: Text('${(p.v / pie.total * 100).round()}%', textAlign: TextAlign.right, style: TextStyle(color: c.ink3))),
                        ]),
                      ),
                    ),
                  for (final e in pie.foreign.entries)
                    if (e.value > 0.5)
                      Padding(padding: const EdgeInsets.only(top: 6), child: BoldText('Από αυτά σε ${currencyOf(e.key).name}: <b>${eur0(e.value)}</b> (${(e.value / pie.total * 100).round()}%)', style: TextStyle(color: c.ink3))),
                ]),
              ),
            ]),
          ]),
        ),
      if (db.cashAccounts().isEmpty)
        Panel(
          color: c.brandSoft,
          padding: const EdgeInsets.all(14),
          child: Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const GText('💵 Παρακολούθηση μετρητών: δημιουργήστε λογαριασμό για το πορτοφόλι.'),
            smallBtn(context, '+ Λογαριασμός «Μετρητά»', () => newCashAccount(context, app), primary: true),
          ]),
        ),
      Panel(
        title: 'Σύνολο ανά μήνα (σε €)',
        child: pts.isEmpty
            ? const EmptyNote('Χρειάζονται υπόλοιπα από τουλάχιστον δύο μήνες.')
            : AreaChart(
                labels: [for (final p in pts) monthsShort[int.parse(p.s.substring(5)) - 1] + (p.s.substring(5) == '01' ? " '${p.s.substring(2, 4)}" : '')],
                tips: [for (final p in pts) ymLabel(p.s)],
                values: [for (final p in pts) p.v],
                color: c.brand,
                fromZero: false,
              ),
      ),
      Panel(
        title: 'Ανά τράπεζα (σε €)',
        child: Column(children: [
          for (final e in banks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                const SizedBox(width: 30, child: GText('🏦', style: TextStyle(fontSize: 18))),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(e.key, style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(value: (e.value / maxB).clamp(.02, 1.0), minHeight: 9, color: c.brand, backgroundColor: c.track),
                    ),
                  ]),
                ),
                SizedBox(width: 110, child: Text(eur0(e.value), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w800))),
              ]),
            ),
        ]),
      ),
    ];
  }

  Widget _group(BuildContext context, Db db, String k) {
    final c = context.hf;
    final (_, label, icon) = kindLabel(k);
    final list = db.accountsOfKind(k);
    final sub = db.kindSubtotal(k);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: '$icon $label  '),
          TextSpan(text: [for (final e in sub.entries) if (e.value != 0) money(e.value, e.key)].join(' + '), style: TextStyle(color: c.ink3, fontWeight: FontWeight.w600)),
        ]), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        for (final a in list) _accRow(context, db, a),
      ]),
    );
  }

  Widget _accRow(BuildContext context, Db db, J a) {
    final c = context.hf;
    final d = db.accDiff(a);
    final cur = strOf(a['currency']);
    final mat = strOf(a['maturity']);
    final parts = <InlineSpan>[
      if (mat.isNotEmpty) gSpan('⏰ λήγει ${shortDate(mat)}', style: TextStyle(fontWeight: FontWeight.w800, color: daysUntil(mat) <= 7 ? c.exp : null)),
      if (truthy(a['owner'])) TextSpan(text: strOf(a['owner'])),
      if (d.lb != null) TextSpan(text: 'ενημ. ${shortDate(d.lb!.date)}'),
      if (d.prev != null && d.diff.abs() > 0.005)
        TextSpan(children: [
          TextSpan(text: '${d.diff > 0 ? '+' : '−'}${money(d.diff.abs(), cur)}', style: TextStyle(color: d.diff < 0 ? c.exp : c.inc, fontWeight: FontWeight.w700)),
          const TextSpan(text: ' από πριν'),
        ]),
    ];
    if (db.isLimited(a)) {
      return RowItem(
        icon: kindLabel(a['kind'] as String?).$3,
        onTap: () => openAccView(context, app, a),
        title: Text(db.accLabel(a), style: const TextStyle(fontWeight: FontWeight.w700)),
        sub: 'Μόνο όσα σας αφορούν',
        amount: money(db.seenSum(a), cur),
        actions: [smallBtn(context, '📒 Κινήσεις', () => openAccView(context, app, a), primary: true)],
      );
    }
    return RowItem(
      icon: kindLabel(a['kind'] as String?).$3,
      onTap: () => openAccView(context, app, a),
      title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(db.accLabel(a), style: const TextStyle(fontWeight: FontWeight.w700)),
        if (parts.isNotEmpty)
          Text.rich(TextSpan(children: [for (var i = 0; i < parts.length; i++) ...[if (i > 0) const TextSpan(text: ' · '), parts[i]]]), style: TextStyle(fontSize: 14, color: c.ink3)),
      ]),
      amount: d.lb != null ? money(d.lb!.balance, cur) : '—',
      actions: [
        smallBtn(context, '📒 Κινήσεις', () => openAccView(context, app, a), primary: true),
        smallBtn(context, '✎ Νέο υπόλοιπο', () => openBal(context, app, a)),
        IconButton(tooltip: 'Στοιχεία λογαριασμού', onPressed: () => openAccForm(context, app, a), icon: const Icon(Icons.settings_outlined)),
      ],
    );
  }

  Widget _closedPanel(BuildContext context, Db db, List<J> closed) => Panel(
        title: '🗄 Κλειστοί λογαριασμοί',
        child: Column(children: [
          for (final a in closed)
            RowItem(
              icon: '🗄',
              title: Text(db.accLabel(a)),
              actions: [IconButton(tooltip: 'Στοιχεία λογαριασμού', onPressed: () => openAccForm(context, app, a), icon: const Icon(Icons.settings_outlined))],
            ),
        ]),
      );
}
