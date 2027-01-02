// HomeFlow · Σελίδα «Πάγια» (recurring.js)
import 'package:flutter/material.dart';
import '../attach.dart';

import '../../app/state.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../data/model.dart';
import '../../data/phase4.dart';
import '../../data/tx.dart';
import '../forms.dart';
import '../forms3.dart';
import '../theme.dart';
import '../widgets.dart';

class RecurringPage extends StatelessWidget {
  const RecurringPage({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    final exp = db.recList('expense'), inc = db.recList('income');
    final pols = db.policies;
    final polDue = pols.where((p) => truthy(p['next']) && daysUntil(strOf(p['next'])) <= 30).length;
    final items = [
      TabItem('expense', 'Πάγια έξοδα', icon: '−', count: exp.length),
      TabItem('income', 'Πάγια έσοδα', icon: '+', count: inc.length),
      TabItem('pol', 'Ασφάλειες και τέλη', icon: '🛡️', count: polDue > 0 ? polDue : pols.length, alert: polDue > 0),
    ];
    final tab = items.any((i) => i.k == app.tabs['recurring']) ? app.tabs['recurring']! : 'expense';
    final list = tab == 'income' ? inc : exp;

    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
        const Text('Πάγια', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          smallBtn(context, '+ Πάγιο έξοδο', () => openRecDialog(context, app, type: 'expense'), primary: true, color: c.exp),
          smallBtn(context, '+ Πάγιο έσοδο', () => openRecDialog(context, app, type: 'income'), primary: true, color: c.inc),
        ]),
      ]),
      const SizedBox(height: 12),
      Panel(
        color: c.brandSoft,
        padding: const EdgeInsets.all(16),
        child: const BoldText('Πάγια είναι τα ποσά που επαναλαμβάνονται, όπως ΔΕΗ, τηλέφωνο, δόσεις, σύνταξη. Καταχωρούνται μία φορά και εμφανίζονται αυτόματα κάθε μήνα στην «Αρχική», στα <b>📌 Προγραμματισμένα</b>, για να πατήσετε <b>«✓ Καταχώρηση»</b>.'),
      ),
      Wrap(spacing: 12, runSpacing: 12, children: [
        _card(context, 'Μηνιαία πάγια έξοδα (κατά προσέγγιση)', eur(db.recMonthly('expense')), c.exp),
        _card(context, 'Μηνιαία πάγια έσοδα (κατά προσέγγιση)', eur(db.recMonthly('income')), c.inc),
      ]),
      const SizedBox(height: 14),
      HfTabs(items: items, current: tab, onSelect: (k) => app.setTab('recurring', k)),
      if (tab == 'pol')
        _polPanel(context, db)
      else
        Panel(
          child: list.isEmpty
              ? const EmptyNote('Δεν υπάρχουν ακόμα πάγια.')
              : Column(children: [for (final r in list) _row(context, db, r)]),
        ),
    ]);
  }

  Widget _card(BuildContext context, String label, String value, Color col) => SizedBox(
        width: 320,
        child: Panel(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: context.hf.ink2, fontWeight: FontWeight.w600)),
            Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: col)),
          ]),
        ),
      );

  Widget _row(BuildContext context, Db db, J r) {
    final c = context.hf;
    final nd = db.nextDue(r);
    final active = truthy(r['active']);
    final total = truthy(r['total']) ? numOf(r['total']).toInt() : 0;
    final until = strOf(r['until']);
    final inst = db.instNo(r, nd ?? curYM());
    final what = total > 0 ? 'δόση' : 'φορά';
    String untilLine = '';
    if (until.isNotEmpty) {
      untilLine = db.recEnded(r)
          ? '<b>Ολοκληρώθηκε ✓</b> (τελευταία $what: ${ymLabel(until)})'
          : '${total > 0 && inst != null ? 'Δόση <b>$inst από $total</b> · ' : ''}τελευταία $what: <b>${ymLabel(until)}</b>'
              '${total > 0 && inst != null ? ' · μένουν ${total - inst + 1} (${eur((total - inst + 1) * numOf(r['amount']))})' : ''}';
    }
    final income = r['type'] == 'income';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      RowItem(
        icon: db.catIcon(r['categoryId']),
        title: Text.rich(TextSpan(children: [
          TextSpan(text: db.catName(r['categoryId']), style: const TextStyle(fontWeight: FontWeight.w700)),
          if (truthy(r['note'])) TextSpan(text: ' — ${r['note']}', style: TextStyle(color: c.ink3)),
          if (!active) TextSpan(text: '  σε διακοπή', style: TextStyle(fontSize: 12, color: c.warn, fontWeight: FontWeight.w700)),
        ])),
        sub: '${db.freqText(r)}${active && nd != null ? ' · επόμενο: ${ymLabel(nd)}' : ''}${truthy(r['person']) ? ' · ${r['person']}' : ''}',
        amount: '${income ? '+' : '−'} ${r['variable'] == true ? '≈ ' : ''}${eur(numOf(r['amount']))}',
        amountColor: income ? c.inc : c.exp,
        actions: db.isLocked(r) ? const [] : [
          smallBtn(context, '✎ Αλλαγή', () => openRecDialog(context, app, r: r)),
          if (active) smallBtn(context, 'Διακοπή', () => _stop(context, db, r)),
          if (!active) smallBtn(context, '▶ Συνέχεια', () => app.resumeRec(r)),
          if (!active)
            IconButton(tooltip: 'Διαγραφή', color: c.exp, icon: const Icon(Icons.delete_outline_rounded), onPressed: () async {
              if (await confirmBox(context, 'Να διαγραφεί εντελώς το πάγιο «${db.catName(r['categoryId'])}»;', body: 'Οι καταχωρημένες πληρωμές διατηρούνται.', ok: 'Διαγραφή', danger: true)) app.deleteRec(r);
            }),
        ],
      ),
      if (untilLine.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 40, bottom: 6), child: BoldText(untilLine, style: TextStyle(fontSize: 14, color: c.ink2))),
    ]);
  }

  // ======================= ασφάλειες και τέλη (policies.js) =======================
  Widget _polPanel(BuildContext context, Db db) {
    final c = context.hf;
    final ps = db.policiesSorted();
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
          const GText('🛡️ Ασφάλειες και τέλη', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          smallBtn(context, '+ Νέα ασφάλεια / τέλος', () => openPolForm(context, app), primary: true),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: BoldText('Καταχωρήστε τις ασφάλειες και τα τέλη κυκλοφορίας με την ημερομηνία της επόμενης πληρωμής. Θα εμφανίζεται υπενθύμιση έναν μήνα πριν. Όταν πληρώσετε, πατήστε «✓ Πληρωμή»: το ποσό καταχωρείται στα έξοδα και η ημερομηνία ενημερώνεται αυτόματα.${ps.isNotEmpty ? ' Σύνολο τον χρόνο: <b>${eur(db.polYearly())}</b>.' : ''}',
              style: TextStyle(color: c.ink3, fontSize: 14)),
        ),
        if (ps.isEmpty) const EmptyNote('Δεν υπάρχουν ακόμα ασφάλειες ή τέλη. Πατήστε «+ Νέα ασφάλεια / τέλος».'),
        for (final p in ps) _polRow(context, p),
      ]),
    );
  }

  Widget _polRow(BuildContext context, J p) {
    final c = context.hf;
    final next = strOf(p['next']), locked = app.db!.isLocked(p);
    final dd = next.isEmpty ? null : daysUntil(next);
    final every = truthy(p['every']) ? numOf(p['every']).toInt() : 12;
    final info = [strOf(p['company']), if (truthy(p['number'])) 'αρ. ${p['number']}', every == 12 ? 'μία φορά τον χρόνο' : every == 1 ? 'κάθε μήνα' : 'κάθε $every μήνες'].where((x) => x.isNotEmpty).join(' · ');
    return RowItem(
      icon: polIcon(p),
      title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: strOf(p['name']), style: const TextStyle(fontWeight: FontWeight.w800)),
          if (truthy(p['what'])) TextSpan(text: ' – ${p['what']}'),
        ])),
        Text(info, style: TextStyle(fontSize: 14, color: c.ink3)),
        next.isEmpty
            ? Text('Χωρίς ημερομηνία', style: TextStyle(fontSize: 14, color: c.ink3))
            : Text.rich(TextSpan(children: [
                const TextSpan(text: 'Επόμενη πληρωμή: '),
                TextSpan(text: shortDate(next), style: TextStyle(fontWeight: FontWeight.w800, color: dd! < 0 ? c.exp : dd <= 30 ? c.warn : null)),
                if (dd < 0) const TextSpan(text: ' (έληξε)') else if (dd <= 30) TextSpan(text: ' (σε $dd μέρες)'),
              ]), style: const TextStyle(fontSize: 15)),
        if (!locked) Padding(padding: const EdgeInsets.only(top: 6), child: AttBlock.of(app, p)),
      ]),
      amount: truthy(p['amount']) ? eur(numOf(p['amount'])) : null,
      amountColor: c.exp,
      actions: locked ? const [] : [
        smallBtn(context, '✎ Αλλαγή', () => openPolForm(context, app, p)),
        smallBtn(context, '✓ Πληρωμή', () => openPolPay(context, app, p), primary: true),
      ],
    );
  }

  Future<void> _stop(BuildContext context, Db db, J r) async {
    final pending = db.recPending(r);
    if (await confirmBox(context, 'Να διακοπεί το πάγιο «${db.catName(r['categoryId'])}»;',
        body: pending > 0 ? 'Θα διαγραφούν και $pending προγραμματισμένες που δεν έχουν πραγματοποιηθεί.' : '', ok: 'Διακοπή')) {
      app.stopRec(r);
    }
  }
}
