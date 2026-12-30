// HomeFlow · Σελίδα «Οφειλές με άλλους» (people.js)
import 'package:flutter/material.dart';
import '../attach.dart';
import '../exports.dart';

import '../../app/state.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../data/model.dart';
import '../../data/phase3.dart';
import '../forms3.dart';
import '../theme.dart';
import '../widgets.dart';

class PeoplePage extends StatelessWidget {
  const PeoplePage({super.key, required this.app});
  final AppState app;

  Widget _bal(BuildContext context, double b, {double size = 18}) => balanceText(context, b, owes: 'Μας οφείλουν', over: 'Οφείλουμε', size: size);

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    final p = db.personById(app.personId);
    if (p != null) return _person(context, db, p);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      pageHead(context, const GText('Οφειλές με άλλους'), [smallBtn(context, '+ Νέο πρόσωπο', () => openPersonForm(context, app), primary: true), smallBtn(context, '📊 Excel', () => exportSummary(app))]),
      Panel(
        color: c.brandSoft,
        padding: const EdgeInsets.all(14),
        child: const BoldText('Παρακολούθηση πληρωμών που κάνουμε για λογαριασμό άλλων και χρημάτων που εισπράττουμε από αυτούς. Τα ποσά αυτά <b>δεν</b> υπολογίζονται στα έσοδα και τα έξοδα του σπιτιού.'),
      ),
      if (db.people.isEmpty)
        const Panel(child: EmptyNote('Δεν υπάρχουν ακόμα πρόσωπα.'))
      else
        cardGrid([
          for (final x in db.people)
            (() {
              final es = listOf(x['entries'])..sort((a, b) => strOf(b['date']).compareTo(strOf(a['date'])));
              final last = es.isEmpty ? null : es.first;
              return Panel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  NameText('🤝 ${x['name']}'),
                  if (truthy(x['note'])) Text(strOf(x['note']), style: TextStyle(color: c.ink3)),
                  const SizedBox(height: 8),
                  _bal(context, db.personBalance(x)),
                  const SizedBox(height: 4),
                  Text(last != null ? 'Τελευταίο: ${last['text']} – ${eur(numOf(last['amount']))} (${shortDate(strOf(last['date']))})' : 'Δεν υπάρχουν ακόμα κινήσεις.', style: TextStyle(color: c.ink3, fontSize: 14.5)),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    smallBtn(context, '− Πληρωμή', () => openPentry(context, app, x, 'out'), primary: true, color: c.exp),
                    smallBtn(context, '+ Είσπραξη', () => openPentry(context, app, x, 'in'), primary: true, color: c.inc),
                    smallBtn(context, '📒 Καρτέλα', () => app.openPerson(strOf(x['id']))),
                  ]),
                ]),
              );
            })(),
        ]),
      _tenantDebts(context, db),
    ]);
  }

  Widget _person(BuildContext context, Db db, J p) {
    final c = context.hf;
    final es = listOf(p['entries'])..sort((a, b) => strOf(a['date']).compareTo(strOf(b['date'])));
    double run = 0;
    final rows = [for (final e in es) (e: e, run: run = round2(run + (e['dir'] == 'out' ? numOf(e['amount']) : -numOf(e['amount']))))].reversed.toList();
    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      pageHead(context, Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(tooltip: 'Όλοι', onPressed: () => app.openPerson(null), icon: const Icon(Icons.arrow_back_rounded)),
        Flexible(child: NameText('🤝 ${p['name']}', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800))),
      ]), [
        smallBtn(context, '− Πληρωμή για λογαριασμό τους', () => openPentry(context, app, p, 'out'), primary: true, color: c.exp),
        smallBtn(context, '+ Είσπραξη', () => openPentry(context, app, p, 'in'), primary: true, color: c.inc),
        if (!db.isLocked(p)) smallBtn(context, '✎', () => openPersonForm(context, app, p)),
      ]),
      Wrap(spacing: 12, children: [
        StatCard(label: 'Τρέχουσα κατάσταση', valueWidget: _bal(context, db.personBalance(p), size: 22)),
        if (!db.isLocked(p)) StatCard(label: 'Σημείωση', valueWidget: Text(truthy(p['note']) ? strOf(p['note']) : '—', style: const TextStyle(fontSize: 16)), width: 420),
      ]),
      Panel(
        padding: const EdgeInsets.all(12),
        child: rows.isEmpty
            ? const EmptyNote('Δεν υπάρχουν ακόμα κινήσεις.')
            : HfTable(
                minWidth: 640,
                headers: const ['Ημερομηνία', 'Περιγραφή', 'Πληρωμές μας', 'Εισπράξεις', 'Υπόλοιπο'],
                right: const {2, 3, 4},
                onTap: (i) => openPentry(context, app, p, strOf(rows[i].e['dir']), rows[i].e),
                rows: [
                  for (final r in rows)
                    [
                      Text(shortDate(strOf(r.e['date']))),
                      Text(strOf(r.e['text'])),
                      Text(r.e['dir'] == 'out' ? eur(numOf(r.e['amount'])) : '', style: TextStyle(color: c.exp)),
                      Text(r.e['dir'] == 'in' ? eur(numOf(r.e['amount'])) : '', style: TextStyle(color: c.inc)),
                      Text('${r.run < 0 ? '−' : ''}${eur(r.run.abs())}', style: TextStyle(fontWeight: FontWeight.w800, color: r.run > 0 ? c.exp : c.inc)),
                    ],
                ],
              ),
      ),
      if (!db.isLocked(p)) Panel(title: '📎 Έγγραφα · αποδείξεις, συμφωνητικά', child: AttBlock.of(app, p)),
    ]);
  }

  // Ενοικιαστές που χρωστάνε: μόνο για να φαίνονται μαζί με τις άλλες οφειλές
  Widget _tenantDebts(BuildContext context, Db db) {
    final c = context.hf;
    final y = now.year;
    final list = [for (final t in db.tenants) (t: t, bal: db.tenantLedger(t).balance, sp: db.tenantYearSplit(t, y))].where((x) => x.bal > 0.005).toList()..sort((a, b) => b.bal.compareTo(a.bal));
    final tot = round2(list.fold<double>(0, (a, x) => a + x.bal));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 18),
      Text.rich(TextSpan(children: [
        gSpan('🔑 Ενοικιαστές με οφειλή  ', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        if (list.isNotEmpty) TextSpan(text: eur(tot), style: TextStyle(color: c.ink3, fontSize: 18)),
      ])),
      Padding(padding: const EdgeInsets.only(top: 2, bottom: 12), child: Text('Υπολογίζονται αυτόματα από τα «Ενοίκια». Οι πληρωμές καταχωρούνται με το κουμπί «💶 Πληρωμή» του ενοικιαστή.', style: TextStyle(color: c.ink3))),
      if (list.isEmpty)
        const Panel(child: EmptyNote('Δεν υπάρχουν ενοικιαστές με οφειλή ✓'))
      else
        cardGrid([
          for (final x in list)
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                NameText('🔑 ${x.t['name']}'),
                if (truthy(x.t['property'])) Text(strOf(x.t['property']), style: TextStyle(color: c.ink3)),
                const SizedBox(height: 8),
                balanceText(context, x.bal),
                const SizedBox(height: 4),
                Text('${x.sp.extra != 0 ? 'Φέτος έδωσε ${eur(x.sp.extra)} έξτρα για την οφειλή.' : 'Φέτος δεν έχει δώσει έξτρα για την οφειλή.'}${numOf(x.t['opening']) != 0 ? ' Παλιό υπόλοιπο: ${eur(numOf(x.t['opening']))}.' : ''}',
                    style: TextStyle(color: c.ink3, fontSize: 14.5)),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  smallBtn(context, '💶 Πληρωμή', () { app.openTenant(strOf(x.t['id'])); payTenant(app, x.t); }, primary: true, color: c.inc),
                  smallBtn(context, '📒 Καρτέλα', () => app.openTenant(strOf(x.t['id']))),
                ]),
              ]),
            ),
        ]),
    ]);
  }
}
