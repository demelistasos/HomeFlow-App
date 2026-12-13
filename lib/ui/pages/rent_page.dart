// HomeFlow · Σελίδα «Ενοίκια», καρτέλα ενοικιαστή, «Για τη δήλωση» και «ΔΕΗ» (rent.js, rent-extras.js)
import 'package:flutter/material.dart';
import '../exports.dart';
import '../attach.dart';

import '../../app/state.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../data/model.dart';
import '../../data/phase3.dart';
import '../../data/tx.dart';
import '../forms3.dart';
import '../theme.dart';
import '../widgets.dart';

class RentPage extends StatelessWidget {
  const RentPage({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final db = app.db!;
    final t0 = db.tenantById(app.tenantId);
    if (t0 != null) return TenantView(app: app, t: t0);
    final c = context.hf;
    final s = curYM();
    final head = pageHead(context, const Text('Ενοίκια'), [
      smallBtn(context, '+ Νέος ενοικιαστής', () => openTenantForm(context, app), primary: true),
      smallBtn(context, '📊 Excel', () => exportSummary(app)),
    ]);
    if (db.tenants.isEmpty) {
      return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
        head,
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Δεν έχετε βάλει ενοικιαστές ακόμα.', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text('Για κάθε ενοικιαστή γράφετε το όνομα και το ενοίκιο. Μετά, κάθε φορά που πληρώνει, πατάτε «Πλήρωσε». Η εφαρμογή βρίσκει μόνη της ποιος χρωστάει και πόσα, και η πληρωμή μπαίνει αυτόματα στα έσοδα.', style: TextStyle(color: c.ink2)),
            const SizedBox(height: 14),
            FilledButton(onPressed: () => openTenantForm(context, app), child: const Text('+ Νέος ενοικιαστής')),
          ]),
        ),
      ]);
    }
    final sum = db.rentSummary(s);
    final active = db.rentActive(s), gone = db.rentGone(s), unpaid = db.rentUnpaid(s), owing = db.rentOwing();
    final pc = db.powerOwedCount();
    final items = [
      TabItem('all', 'Όλοι', icon: '🏠', count: active.length),
      TabItem('unpaid', 'Δεν πλήρωσαν τον μήνα', icon: '⏳', count: unpaid.length, alert: unpaid.isNotEmpty),
      TabItem('owing', 'Χρωστάνε', icon: '💶', count: owing.length, alert: owing.isNotEmpty),
      if (gone.isNotEmpty) TabItem('gone', 'Έφυγαν', icon: '🚪', count: gone.length),
      const TabItem('decl', 'Για τη δήλωση', icon: '🧾'),
      TabItem('power', db.powers.length > 1 ? 'ΔΕΗ μοιράσματα' : (db.powers.isNotEmpty ? strOf(db.powers.first['name']) : 'ΔΕΗ'), icon: '⚡', count: pc, alert: pc > 0),
    ];
    final tab = items.any((i) => i.k == app.tabs['rent']) ? app.tabs['rent']! : 'all';
    final list = switch (tab) { 'unpaid' => unpaid, 'owing' => owing, 'gone' => gone, _ => active };
    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      head,
      Wrap(spacing: 12, children: [
        StatCard(label: 'Ενοίκια ${months[now.month - 1]}', value: eur(sum.expect), sub: 'όσα πρέπει να μπουν αυτόν τον μήνα'),
        StatCard(label: 'Πληρώθηκαν ως τώρα', value: eur(sum.got), color: c.inc, sub: sum.gotExtra > 0.005 ? 'ενοίκιο ${eur(sum.got - sum.gotExtra)} + ${eur(sum.gotExtra)} για παλιές οφειλές' : 'μέσα σε αυτόν τον μήνα'),
        StatCard(label: 'Χρωστάνε συνολικά', value: eur(sum.owed), color: c.exp, sub: 'μαζί με παλιές οφειλές'),
      ]),
      HfTabs(items: items, current: tab, onSelect: (k) => app.setTab('rent', k)),
      if (tab == 'decl')
        _DeclPanel(app: app)
      else if (tab == 'power')
        _PowerPanel(app: app)
      else if (list.isEmpty)
        const Panel(child: EmptyNote('Κανείς εδώ ✓'))
      else
        cardGrid([for (final t in list) _tenantCard(context, db, t, s)]),
    ]);
  }

  Widget _tenantCard(BuildContext context, Db db, J t, String s) {
    final c = context.hf;
    final st = db.tenantActiveIn(t, s) ? db.tenantMonthStatus(t, s) : null;
    final led = db.tenantLedger(t);
    final pays = db.tenantPayments(t);
    final last = pays.isEmpty ? null : pays.last;
    final share = db.shareOf(t);
    final leftGone = truthy(t['end']) && lt(strOf(t['end']), s);
    final small = TextStyle(color: c.ink3, fontSize: 14.5);
    String d(String x) => x.isEmpty ? '' : shortDate(x);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(strOf(t['name']), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              Text('${truthy(t['property']) ? '${t['property']} · ' : ''}Ενοίκιο ${eur(db.currentRent(t))} τον μήνα', style: TextStyle(color: c.ink3)),
            ]),
          ),
          st != null ? statusPill(context, st.text, st.cls) : statusPill(context, 'Έφυγε', 'wait'),
        ]),
        const SizedBox(height: 10),
        balanceText(context, led.balance),
        const SizedBox(height: 4),
        Text(last != null ? 'Τελευταία πληρωμή: ${eur(db.paidOf(last))} ${last['dayKnown'] == false ? 'τον' : 'στις'} ${dateLabel(last)}' : 'Δεν έχει καταγραφεί πληρωμή.', style: small),
        if (share != 100) Text('Δικό μας το ${jsNumS(share)}%: ${eur(db.currentRent(t) * share / 100)} τον μήνα', style: small),
        if (truthy(t['leaseEnd']) || truthy(t['adjust']))
          Text([
            if (truthy(t['leaseEnd'])) '📄 Συμβόλαιο ως ${d(strOf(t['leaseEnd']))}',
            if (truthy(t['adjust'])) '📈 Αναπροσαρμογή ${d(strOf(t['adjust']))}',
          ].join(' · '), style: small.copyWith(color: [strOf(t['leaseEnd']), strOf(t['adjust'])].any((x) => x.isNotEmpty && daysUntil(x) <= 30) ? c.exp : null)),
        if (leftGone) Text('🚪 Έφυγε· τελευταίος μήνας ${ymLabel(strOf(t['end']))}. Ξενοίκιαστο από ${ymLabel(addMonths(strOf(t['end']), 1))}.', style: small),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (!(leftGone && led.balance <= 0.005)) smallBtn(context, '💶 Πλήρωσε', () => payTenant(app, t), primary: true, color: c.inc),
          smallBtn(context, '📒 Καρτέλα', () => app.openTenant(strOf(t['id']))),
          leftGone ? smallBtn(context, '↩ Δεν έφυγε', () => unleaveTenant(context, app, t)) : smallBtn(context, '🚪 Ξενοικιάστηκε', () => openLeave(context, app, t)),
        ]),
      ]),
    );
  }
}

String jsNumS(num n) => n == n.roundToDouble() ? n.toInt().toString() : '$n';

class TenantView extends StatelessWidget {
  const TenantView({super.key, required this.app, required this.t});
  final AppState app;
  final J t;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    final led = db.tenantLedger(t);
    final rows = led.rows.reversed.toList();
    final share = db.shareOf(t);
    final gone = truthy(t['end']) && lt(strOf(t['end']), curYM());
    final ys = db.tenantYearSplit(t, now.year);
    final opening = numOf(t['opening']);
    final muted = Text('—', style: TextStyle(color: c.ink3));
    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      pageHead(context, Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(tooltip: 'Όλοι οι ενοικιαστές', onPressed: () => app.openTenant(null), icon: const Icon(Icons.arrow_back_rounded)),
        Flexible(child: Text('🏠 ${t['name']}')),
      ]), [
        smallBtn(context, '💶 Πλήρωσε', () => payTenant(app, t), primary: true, color: c.inc),
        smallBtn(context, '✎ Στοιχεία', () => openTenantForm(context, app, t)),
        gone ? smallBtn(context, '↩ Δεν έφυγε', () => unleaveTenant(context, app, t)) : smallBtn(context, '🚪 Ξενοικιάστηκε', () => openLeave(context, app, t)),
      ]),
      Wrap(spacing: 12, children: [
        StatCard(label: 'Σήμερα', valueWidget: balanceText(context, led.balance, size: 22)),
        StatCard(
          label: 'Ενοίκιο',
          value: eur(db.currentRent(t)),
          sub: '${strOf(t['property'])}${truthy(t['dueDay']) ? ' · πληρώνει στις ${jsNumS(numOf(t['dueDay']))} του μήνα' : ''}${share != 100 ? '\nΔικό μας το ${jsNumS(share)}%: ${eur(db.currentRent(t) * share / 100)}' : ''}',
        ),
        StatCard(label: 'Από', value: ymLabel(strOf(t['start'])), sub: '${truthy(t['end']) ? 'Έφυγε: ${ymLabel(strOf(t['end']))}' : ''}${opening != 0 ? '${truthy(t['end']) ? ' · ' : ''}Παλιό υπόλοιπο: ${eur(opening)}' : ''}'),
      ]),
      if (ys.contract != 0 || ys.extra != 0)
        Panel(
          color: c.brandSoft,
          padding: const EdgeInsets.all(14),
          child: BoldText('<b>${now.year}:</b> ενοίκια συμβολαίου ${eur(ys.contract)} · πλήρωσε για ενοίκιο <b>${eur(ys.rent)}</b>${ys.extra != 0 ? ' · και <b>${eur(ys.extra)}</b> έξτρα για παλιές οφειλές' : ''}. Στον λογιστή δίνετε τα ενοίκια του συμβολαίου (Ενοίκια › Για τη δήλωση).'),
        ),
      if (truthy(t['note'])) Panel(color: c.warnSoft, padding: const EdgeInsets.all(14), child: Text(strOf(t['note']))),
      Panel(
        padding: const EdgeInsets.all(12),
        child: HfTable(
          minWidth: 860,
          headers: const ['Μήνας', 'Ενοίκιο', 'Πλήρωσε για ενοίκιο', '+ Για παλιά οφειλή', 'Πότε', 'Κατάσταση', 'Χρωστάει'],
          right: const {1, 2, 3, 6},
          rows: [
            for (final r in rows)
              (() {
                final st = db.tenantMonthStatus(t, r.s);
                final x = splitPaid(r.due, r.paid);
                return <Widget>[
                  Text(ymLabel(r.s), style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(eur(r.due)),
                  r.paid != 0 ? Text(eur(x.rent), style: TextStyle(color: c.inc)) : muted,
                  x.extra != 0 ? Text(eur(x.extra), style: const TextStyle(fontWeight: FontWeight.w800)) : muted,
                  Wrap(spacing: 4, runSpacing: 4, children: [
                    for (final p in r.pays)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text('${p['dayKnown'] == false ? '' : '${int.parse(strOf(p['date']).substring(8, 10))}/${int.parse(strOf(p['date']).substring(5, 7))} · '}${eur(db.paidOf(p))}'),
                        onPressed: () => app.hooks?.openTx('', id: strOf(p['id'])),
                      ),
                  ]),
                  statusPill(context, st.text, st.cls),
                  Text(r.bal < -0.005 ? '−${eur(-r.bal)}' : eur(r.bal), style: TextStyle(fontWeight: FontWeight.w800, color: r.bal > 0.005 ? c.exp : c.inc)),
                ];
              })(),
            if (opening != 0)
              [Text('Πριν τον ${ymLabel(strOf(t['start']))}', style: TextStyle(color: c.ink3)), Text('Παλιό υπόλοιπο', style: TextStyle(color: c.ink3)), const SizedBox(), const SizedBox(), const SizedBox(), const SizedBox(), Text(eur(opening), style: const TextStyle(fontWeight: FontWeight.w800))],
          ],
        ),
      ),
      if (led.later.isNotEmpty) Text('Υπάρχουν και ${led.later.length} πληρωμές με μελλοντική ημερομηνία, που έχουν αφαιρεθεί ήδη από την οφειλή.', style: TextStyle(color: c.ink3)),
      Panel(title: '📎 Έγγραφα · μισθωτήριο, αποδείξεις κ.λπ.', child: AttBlock.of(app, t)),
    ]);
  }
}

class _DeclPanel extends StatelessWidget {
  const _DeclPanel({required this.app});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    final year = app.declYear;
    final rows = db.declRows(year);
    double tot(double Function(DeclRow) f) => round2(rows.fold<double>(0, (a, r) => a + f(r)));
    final muted = Text('—', style: TextStyle(color: c.ink3));
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 12, runSpacing: 8, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
          const Text('🧾 Ενοίκια για τη δήλωση', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          yearNav(context, '$year', () { app.declYear--; app.refresh(); }, () { app.declYear++; app.refresh(); }),
        ]),
        const SizedBox(height: 10),
        if (rows.isEmpty)
          EmptyNote('Δεν υπάρχουν ενοίκια για το $year.')
        else ...[
          HfTable(
            minWidth: 820,
            headers: const ['Ενοικιαστής', 'Ενοίκιο × μήνες', 'Ενοίκια χρονιάς', 'Δικό μας', 'Εισπράχθηκαν για ενοίκιο', '+ Για παλιές οφειλές'],
            right: const {1, 2, 3, 4, 5},
            rows: [
              for (final r in rows)
                [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(strOf(r.t['name']), style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (truthy(r.t['property'])) Text(strOf(r.t['property']), style: TextStyle(color: c.ink3, fontSize: 13.5)),
                  ]),
                  r.months != 0 ? Text('${r.rents.map(eur).join(' → ')} × ${r.months}', textAlign: TextAlign.right) : Text('δεν ήταν νοικιασμένο', style: TextStyle(color: c.ink3)),
                  Text(eur(r.contract)),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(eur(r.ours), style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (r.share != 100) Text('το ${jsNumS(r.share)}%', style: TextStyle(color: c.ink3, fontSize: 13.5)),
                  ]),
                  Text(eur(r.rentPaid), style: TextStyle(color: r.rentPaid + 0.005 < r.contract ? c.exp : c.inc)),
                  r.extra != 0 ? Text(eur(r.extra)) : muted,
                ],
              [
                const Text('Σύνολο', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(),
                Text(eur(tot((r) => r.contract)), style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(eur(tot((r) => r.ours)), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                Text(eur(tot((r) => r.rentPaid)), style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(eur(tot((r) => r.extra)), style: const TextStyle(fontWeight: FontWeight.w800)),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text('«Ενοίκια χρονιάς» = ενοίκιο × μήνες που ήταν νοικιασμένο, όπως το υπολογίζατε στο Excel. «Δικό μας ποσό» είναι αυτό που αναλογεί σε εμάς με το ποσοστό. Η τελευταία στήλη δείχνει τι πληρώθηκε πραγματικά μέσα στη χρονιά (κόκκινο αν πληρώθηκαν λιγότερα).',
              style: TextStyle(color: c.ink3, fontSize: 14)),
        ],
      ]),
    );
  }
}

class _PowerPanel extends StatelessWidget {
  const _PowerPanel({required this.app});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    final hadNone = db.powers.isEmpty;
    final cfg = db.powerCfg(app.powerId);
    if (hadNone) WidgetsBinding.instance.addPostFrameCallback((_) => app.changed());
    final bills = db.billsOf(cfg)..sort((a, b) => strOf(b['to']).compareTo(strOf(a['to'])));
    final owed = db.powerOwed(cfg);
    final g = numOf(cfg['georgeShare']);
    Widget part(J b, String k) {
      final p = (b[k] as Map).cast<String, dynamic>();
      final isRest = k == 'rest';
      final payer = isRest ? truthy(p['tenant']) : truthy(p['who']);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [TextSpan(text: '${p['who']}: '), TextSpan(text: eur(numOf(p['amount'])), style: const TextStyle(fontWeight: FontWeight.w800))])),
        if (payer)
          Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (truthy(p['paid'])) ...[
              statusPill(context, '✓ Τα έδωσε', 'ok'),
              IconButton(tooltip: 'Δεν τα έδωσε', visualDensity: VisualDensity.compact, onPressed: () { db.pbPaid(cfg, strOf(b['id']), k, false); app.changed(); }, icon: const Icon(Icons.undo_rounded, size: 18)),
            ] else
              smallBtn(context, '✓ Τα έδωσε', () {
                db.pbPaid(cfg, strOf(b['id']), k, true);
                app.changed();
                app.toast('${p['who']}: τα έδωσε (${eur(numOf(p['amount']))})');
              }, primary: true, color: c.inc),
          ])
        else if (isRest)
          Text('ξενοίκιαστο: εμείς${g != 0 ? ' · Γιώργος ${jsNumS(g)}%: ${eur(numOf(p['amount']) * g / 100)}' : ''}', style: TextStyle(color: c.ink3, fontSize: 13.5)),
      ]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in db.powers) ChoiceChip(label: Text('⚡ ${p['name']}'), selected: p['id'] == cfg['id'], onSelected: (_) { app.powerId = strOf(p['id']); app.refresh(); }),
          ActionChip(
            label: const Text('+ Νέο μοίρασμα ΔΕΗ (άλλο ακίνητο)'),
            onPressed: () {
              final n = db.newPowerCfg('ΔΕΗ ${db.powers.length + 1}');
              db.powers.add(n);
              app.powerId = strOf(n['id']);
              app.changed();
              openPset(context, app, n);
            },
          ),
        ]),
      ),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('⚡ ${cfg['name']}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Wrap(spacing: 8, children: [
              smallBtn(context, '+ Νέος λογαριασμός ΔΕΗ', () => openPbill(context, app, cfg), primary: true),
              smallBtn(context, '⚙️ Ρυθμίσεις', () => openPset(context, app, cfg)),
            ]),
          ]),
          const SizedBox(height: 8),
          BoldText(
              'Ο λογαριασμός μοιράζεται έτσι: <b>${db.pwWho(cfg['meteredTenantId'], strOf(cfg['meteredName']))}</b> πληρώνει όσες kWh δείχνει ο υπομετρητής × την τιμή της kWh, και δημοτικά τέλη για ${numFmt(numOf(cfg['meteredM2']))} τ.μ. από τα ${numFmt(numOf(cfg['totalM2']))}. '
              'Τα υπόλοιπα πάνε στο <b>${cfg['restName']}</b>: ${truthy(cfg['restTenantId']) ? 'τα πληρώνει ο/η <b>${db.pwWho(cfg['restTenantId'], '')}</b>' : 'είναι <b>ξενοίκιαστο</b>, τα πληρώνουμε εμείς${g != 0 ? ' (μισά με τον Γιώργο)' : ''}'}.',
              style: TextStyle(color: c.ink2)),
          if (owed > 0.005) Padding(padding: const EdgeInsets.only(top: 10), child: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: c.warnSoft, borderRadius: BorderRadius.circular(14)), child: BoldText('Χρωστάνε για ρεύμα: <b>${eur(owed)}</b>'))),
          const SizedBox(height: 10),
          if (bills.isEmpty)
            const EmptyNote('Δεν έχει γραφτεί λογαριασμός ακόμα. Όταν έρθει ο λογαριασμός της ΔΕΗ, πατήστε «+ Νέος λογαριασμός ΔΕΗ» και γράψτε τις kWh, την αξία ρεύματος, τα δημοτικά τέλη και την ένδειξη του υπομετρητή. Η εφαρμογή βγάζει μόνη της ποιος πληρώνει τι.')
          else
            HfTable(
              minWidth: 820,
              headers: const ['Περίοδος', 'Λογαριασμός', 'Υπομετρητής', 'Υπόλοιπο', ''],
              right: const {1},
              rows: [
                for (final b in bills)
                  [
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${shortDate(strOf(b['from']))} – ${shortDate(strOf(b['to']))}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('${int0(numOf(b['kwh']))} kWh · υπομετρητής ${int0(numOf(b['sub']))} kWh', style: TextStyle(color: c.ink3, fontSize: 13.5)),
                    ]),
                    Text(eur(numOf(b['total'])), style: const TextStyle(fontWeight: FontWeight.w800)),
                    truthy((b['metered'] as Map)['who']) ? part(b, 'metered') : const SizedBox(),
                    part(b, 'rest'),
                    IconButton(tooltip: 'Αλλαγή', onPressed: () => openPbill(context, app, cfg, b), icon: const Icon(Icons.edit_outlined)),
                  ],
              ],
            ),
        ]),
      ),
    ]);
  }
}
