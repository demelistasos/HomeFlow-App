// HomeFlow · Σελίδα «Εφορία» (tax.js)
import 'package:flutter/material.dart';
import '../exports.dart';

import '../../app/state.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../data/model.dart';
import '../../data/phase3.dart';
import '../forms3.dart';
import '../theme.dart';
import '../widgets.dart';

class TaxPage extends StatelessWidget {
  const TaxPage({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    final year = app.taxYear;
    final ty = db.taxYear(year);
    final td = todayStr();
    String short(String n) => n.replaceAll('Φόρος εισοδήματος', 'Φόρος εισοδ.').replaceAll(RegExp(r'\s*\(.*?\)\s*'), ' ').replaceFirst(RegExp(r'\s+\d{4}$'), '').trim();
    bool inYear(J i) => int.parse(strOf(i['due']).substring(0, 4)) == year;
    final items = [
      TabItem('next', 'Επόμενες δόσεις', icon: '📅', count: ty.list.where((x) => !truthy(x.i['paid'])).length, alert: ty.overdue.isNotEmpty),
      for (final t in ty.obligations)
        TabItem(strOf(t['id']), '${short(strOf(t['name']))} – ${t['person']}', icon: '🏛️',
            count: db.instOf(t).where((i) => !truthy(i['paid']) && inYear(i)).length, alert: db.instOf(t).any((i) => !truthy(i['paid']) && lt(strOf(i['due']), td))),
    ];
    final tab = items.any((i) => i.k == app.tabs['tax']) ? app.tabs['tax']! : 'next';
    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      pageHead(context, yearNav(context, 'Εφορία $year', () { app.taxYear--; app.refresh(); }, () { app.taxYear++; app.refresh(); }), [
        smallBtn(context, '+ Νέα οφειλή', () => openTaxForm(context, app), primary: true),
        smallBtn(context, '📊 Excel', () => exportSummary(app)),
      ]),
      Wrap(spacing: 12, children: [
        StatCard(label: 'Δόσεις που πληρώθηκαν', value: eur(ty.paid), color: c.inc, sub: db.taxes.any(db.isLocked) ? null : 'Όλα τα έξοδα εφορίας $year: ${eur(ty.spent)}'),
        StatCard(label: 'Υπόλοιπο προς πληρωμή', value: eur(ty.left), color: c.exp),
        StatCard(
          label: 'Ληξιπρόθεσμες',
          value: ty.overdue.isNotEmpty ? '${ty.overdue.length}' : '0 ✓',
          color: ty.overdue.isNotEmpty ? c.exp : c.inc,
          subWidget: ty.overdue.isNotEmpty ? smallBtn(context, '✓ Πληρωμή όλων των ληξιπρόθεσμων', () => payOverdueTaxes(context, app)) : null,
        ),
      ]),
      HfTabs(items: items, current: tab, onSelect: (k) => app.setTab('tax', k)),
      if (tab == 'next') ...[
        if (ty.obligations.isEmpty)
          Panel(child: EmptyNote('Δεν υπάρχουν δόσεις για το $year. Πατήστε «+ Νέα οφειλή» για να προσθέσετε π.χ. ΕΝΦΙΑ ή φόρο εισοδήματος.'))
        else if (ty.next.isEmpty)
          const Panel(child: EmptyNote('Όλες οι δόσεις της χρονιάς πληρώθηκαν ✓'))
        else
          Panel(
            title: '📅 Επόμενες δόσεις',
            child: Column(children: [
              for (final x in ty.next)
                RowItem(
                  icon: '🏛️',
                  title: Text.rich(TextSpan(children: [TextSpan(text: strOf(x.t['name']), style: const TextStyle(fontWeight: FontWeight.w800)), TextSpan(text: ' – ${x.t['person']}')])),
                  sub: 'δόση ${x.k + 1} από ${db.instOf(x.t).length} · λήγει ${shortDate(strOf(x.i['due']))}',
                  subColor: lt(strOf(x.i['due']), td) ? c.exp : null,
                  amount: eur(numOf(x.i['amount'])),
                  amountColor: c.exp,
                  actions: [smallBtn(context, '✓ Πληρωμή', () => openTaxPay(context, app, x.t, x.k), primary: true)],
                ),
            ]),
          ),
      ] else
        for (final t in ty.obligations.where((t) => t['id'] == tab)) _obligation(context, db, t),
    ]);
  }

  Widget _obligation(BuildContext context, Db db, J t) {
    final c = context.hf;
    final inst = db.instOf(t);
    final pd = inst.where((i) => truthy(i['paid'])).length;
    final rest = round2(inst.where((i) => !truthy(i['paid'])).fold<double>(0, (a, i) => a + numOf(i['amount'])));
    final td = todayStr();
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text.rich(TextSpan(children: [
              gSpan('🏛️ ${t['name']} – ${t['person']}  ', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              TextSpan(text: '$pd από ${inst.length} δόσεις πληρωμένες${rest != 0 ? ' · μένουν ${eur(rest)}' : ' · εξοφλήθηκε ✓'}', style: TextStyle(color: c.ink3)),
            ])),
          ),
          if (!db.isLocked(t)) IconButton(tooltip: 'Αλλαγή', onPressed: () => openTaxForm(context, app, t), icon: const Icon(Icons.edit_outlined)),
        ]),
        const SizedBox(height: 8),
        ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: pd / (inst.isEmpty ? 1 : inst.length), minHeight: 10, color: c.inc, backgroundColor: c.track)),
        const SizedBox(height: 10),
        HfTable(
          minWidth: 560,
          headers: const ['#', 'Λήξη', 'Ποσό', 'Κατάσταση', ''],
          right: const {2, 4},
          rows: [
            for (var k = 0; k < inst.length; k++)
              (() {
                final i = inst[k];
                final paid = truthy(i['paid']);
                final late = !paid && lt(strOf(i['due']), td);
                return <Widget>[
                  Text('${k + 1}'),
                  Text(shortDate(strOf(i['due']))),
                  Text(eur(numOf(i['amount'])), style: const TextStyle(fontWeight: FontWeight.w800)),
                  paid
                      ? statusPill(context, '✓ Πληρώθηκε${truthy(i['paidDate']) ? ' ${shortDate(strOf(i['paidDate']))}' : ''}', 'ok')
                      : late ? statusPill(context, 'Έληξε', 'late') : statusPill(context, 'Εκκρεμεί', 'wait'),
                  paid ? db.isLocked(i) ? const SizedBox() : smallBtn(context, '↩ Αναίρεση', () => unpayTax(context, app, t, k)) : smallBtn(context, '✓ Πληρωμή', () => openTaxPay(context, app, t, k), primary: true),
                ];
              })(),
          ],
        ),
      ]),
    );
  }
}
