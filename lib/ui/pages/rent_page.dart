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
    // μέλος που βλέπει μόνο όσα ενοίκια του άνοιξε ο admin: χωρίς δήλωση, ΔΕΗ και νέους ενοικιαστές
    final watch = db.tenants.isNotEmpty && db.tenants.every(db.isLocked);
    final head = pageHead(context, const Text('Ενοίκια'), watch ? const [] : [
      smallBtn(context, '+ Νέος ενοικιαστής', () => openTenantForm(context, app), primary: true),
      smallBtn(context, '📊 Excel', () => exportSummary(app)),
    ]);
    if (db.tenants.isEmpty) {
      return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
        head,
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Δεν υπάρχουν ακόμα ενοικιαστές.', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text('Για κάθε ενοικιαστή γράφετε το όνομα και το ενοίκιο. Κάθε φορά που πληρώνει, πατάτε «Πληρωμή». Η οφειλή υπολογίζεται αυτόματα και η πληρωμή καταχωρείται στα έσοδα.', style: TextStyle(color: c.ink2)),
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
      TabItem('unpaid', 'Εκκρεμή ενοίκια μήνα', icon: '⏳', count: unpaid.length, alert: unpaid.isNotEmpty),
      TabItem('owing', 'Με οφειλή', icon: '💶', count: owing.length, alert: owing.isNotEmpty),
      if (gone.isNotEmpty) TabItem('gone', 'Πρώην ενοικιαστές', icon: '🚪', count: gone.length),
      if (!watch) const TabItem('decl', 'Για τη δήλωση', icon: '🧾'),
      if (!watch) TabItem('power', db.powers.length > 1 ? 'Επιμερισμοί ΔΕΗ' : (db.powers.isNotEmpty ? strOf(db.powers.first['name']) : 'ΔΕΗ'), icon: '⚡', count: pc, alert: pc > 0),
    ];
    final tab = items.any((i) => i.k == app.tabs['rent']) ? app.tabs['rent']! : 'all';
    final list = switch (tab) { 'unpaid' => unpaid, 'owing' => owing, 'gone' => gone, _ => active };
    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      head,
      if (isPhone(context))
        TotalsCard(
          label: 'Ενοίκια ${monthsGen[now.month - 1]}',
          value: eur(sum.expect),
          note: 'αναμενόμενα',
          parts: [
            TotalsPart(label: 'Εισπράχθηκαν', value: eur(sum.got), color: c.inc, sub: sum.gotExtra > 0.005 ? 'μαζί με ${eur(sum.gotExtra)} για παλιές οφειλές' : null),
            TotalsPart(label: 'Συνολικές οφειλές', value: eur(sum.owed), color: c.exp),
          ],
        )
      else
        Wrap(spacing: 12, children: [
        StatCard(label: 'Ενοίκια ${monthsGen[now.month - 1]}', value: eur(sum.expect), sub: 'αναμενόμενα για τον μήνα'),
        StatCard(label: 'Εισπράχθηκαν', value: eur(sum.got), color: c.inc, sub: sum.gotExtra > 0.005 ? 'ενοίκιο ${eur(sum.got - sum.gotExtra)} + ${eur(sum.gotExtra)} για παλιές οφειλές' : 'εντός του μήνα'),
        StatCard(label: 'Συνολικές οφειλές', value: eur(sum.owed), color: c.exp, sub: 'μαζί με τις παλιές'),
      ]),
      if (watch) _MonthStory(app: app, sum: sum),
      HfTabs(items: items, current: tab, onSelect: (k) => app.setTab('rent', k)),
      if (tab == 'decl')
        _DeclPanel(app: app)
      else if (tab == 'power')
        _PowerPanel(app: app)
      else if (list.isEmpty)
        const Panel(child: EmptyNote('Δεν υπάρχουν εγγραφές ✓'))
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
              NameText(strOf(t['name'])),
              Text('${truthy(t['property']) ? '${t['property']} · ' : ''}Ενοίκιο ${eur(db.currentRent(t))} τον μήνα', style: TextStyle(color: c.ink3)),
            ]),
          ),
          st != null ? statusPill(context, st.text, st.cls) : statusPill(context, 'Αποχώρησε', 'wait'),
        ]),
        const SizedBox(height: 10),
        balanceText(context, led.balance),
        const SizedBox(height: 4),
        Text(last != null ? 'Τελευταία πληρωμή: ${eur(db.paidOf(last))} ${last['dayKnown'] == false ? 'τον' : 'στις'} ${dateLabel(last)}' : 'Δεν έχει καταγραφεί πληρωμή.', style: small),
        if (share != 100) Text('Μερίδιό μας ${jsNumS(share)}%: ${eur(db.currentRent(t) * share / 100)} τον μήνα', style: small),
        if (truthy(t['leaseEnd']) || truthy(t['adjust']))
          Text.rich(TextSpan(children: [
            if (truthy(t['leaseEnd'])) gSpan('📄 Συμβόλαιο ως ${d(strOf(t['leaseEnd']))}'),
            if (truthy(t['leaseEnd']) && truthy(t['adjust'])) const TextSpan(text: ' · '),
            if (truthy(t['adjust'])) gSpan('📈 Αναπροσαρμογή ${d(strOf(t['adjust']))}'),
          ]), style: small.copyWith(color: [strOf(t['leaseEnd']), strOf(t['adjust'])].any((x) => x.isNotEmpty && daysUntil(x) <= 30) ? c.exp : null)),
        if (leftGone) GText('🚪 Αποχώρησε· τελευταίος μήνας ${ymLabel(strOf(t['end']))}. Κενό από ${ymLabel(addMonths(strOf(t['end']), 1))}.', style: small),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (!(leftGone && led.balance <= 0.005)) smallBtn(context, '💶 Πληρωμή', () => payTenant(app, t), primary: true, color: c.inc),
          smallBtn(context, '📒 Καρτέλα', () => app.openTenant(strOf(t['id']))),
          if (!db.isLocked(t)) leftGone ? smallBtn(context, '↩ Ακύρωση αποχώρησης', () => unleaveTenant(context, app, t)) : smallBtn(context, '🚪 Αποχώρηση', () => openLeave(context, app, t)),
        ]),
      ]),
    );
  }
}

String jsNumS(num n) => n == n.roundToDouble() ? n.toInt().toString() : '$n';

/// Για το μέλος που παρακολουθεί ενοίκια: ο μήνας με απλά λόγια
class _MonthStory extends StatelessWidget {
  const _MonthStory({required this.app, required this.sum});
  final AppState app;
  final ({double expect, double got, double gotExtra, double owed}) sum;
  @override
  Widget build(BuildContext context) {
    final c = context.hf, m = monthsGen[now.month - 1];
    final rent = round2(sum.got - sum.gotExtra), left = round2(sum.expect - rent);
    final old = round2(sum.owed - (left > 0 ? left : 0));
    return Panel(
      color: c.brandSoft,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        BoldText(sum.expect == 0 ? 'Αυτόν τον μήνα δεν περιμένουμε ενοίκιο.'
            : left > 0.005 ? 'Τα ενοίκια $m: περιμένουμε <b>${eur(sum.expect)}</b>, ήρθαν <b>${eur(rent)}</b>, άρα λείπουν <b>${eur(left)}</b>.'
            : 'Τα ενοίκια $m, <b>${eur(sum.expect)}</b>, πληρώθηκαν όλα ✓'),
        if (old > 0.005) Padding(padding: const EdgeInsets.only(top: 6), child: BoldText('Μένουν και <b>${eur(old)}</b> από προηγούμενους μήνες. Η «οφειλή» είναι όσα έπρεπε να έχουν πληρωθεί και δεν πληρώθηκαν.')),
        const SizedBox(height: 6),
        Text('Μόλις πληρώσει κάποιος, πατήστε «Πληρωμή» και γράψτε πόσα και πότε. Δεν μετράει στα δικά σας έσοδα.', style: TextStyle(color: c.ink2)),
      ]),
    );
  }
}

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
        Flexible(child: NameText('🏠 ${t['name']}', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800))),
      ]), [
        smallBtn(context, '💶 Πληρωμή', () => payTenant(app, t), primary: true, color: c.inc),
        if (!db.isLocked(t)) smallBtn(context, '✎ Στοιχεία', () => openTenantForm(context, app, t)),
        if (!db.isLocked(t)) gone ? smallBtn(context, '↩ Ακύρωση αποχώρησης', () => unleaveTenant(context, app, t)) : smallBtn(context, '🚪 Αποχώρηση', () => openLeave(context, app, t)),
      ]),
      Wrap(spacing: 12, children: [
        StatCard(label: 'Τρέχουσα κατάσταση', valueWidget: balanceText(context, led.balance, size: 22)),
        StatCard(
          label: 'Ενοίκιο',
          value: eur(db.currentRent(t)),
          sub: '${strOf(t['property'])}${truthy(t['dueDay']) ? ' · πληρωμή στις ${jsNumS(numOf(t['dueDay']))} του μήνα' : ''}${share != 100 ? '\nΜερίδιό μας ${jsNumS(share)}%: ${eur(db.currentRent(t) * share / 100)}' : ''}',
        ),
        StatCard(label: 'Έναρξη', value: ymLabel(strOf(t['start'])), sub: '${truthy(t['end']) ? 'Αποχώρηση: ${ymLabel(strOf(t['end']))}' : ''}${opening != 0 ? '${truthy(t['end']) ? ' · ' : ''}Παλιό υπόλοιπο: ${eur(opening)}' : ''}'),
      ]),
      if (ys.contract != 0 || ys.extra != 0)
        Panel(
          color: c.brandSoft,
          padding: const EdgeInsets.all(14),
          child: BoldText('<b>${now.year}:</b> ενοίκια συμβολαίου ${eur(ys.contract)} · πληρωμές ενοικίου <b>${eur(ys.rent)}</b>${ys.extra != 0 ? ' · και <b>${eur(ys.extra)}</b> για παλιές οφειλές' : ''}.${db.isLocked(t) ? '' : ' Για τον λογιστή ισχύουν τα ενοίκια του συμβολαίου (Ενοίκια › Για τη δήλωση).'}'),
        ),
      if (truthy(t['note'])) Panel(color: c.warnSoft, padding: const EdgeInsets.all(14), child: Text(strOf(t['note']))),
      Panel(
        padding: const EdgeInsets.all(12),
        child: HfTable(
          minWidth: 860,
          headers: const ['Μήνας', 'Ενοίκιο', 'Πληρωμή ενοικίου', '+ Παλιά οφειλή', 'Ημερομηνία', 'Κατάσταση', 'Οφειλή'],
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
      if (!db.isLocked(t)) Panel(title: '📎 Έγγραφα · μισθωτήριο, αποδείξεις κ.λπ.', child: AttBlock.of(app, t)),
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
          const GText('🧾 Ενοίκια για τη δήλωση', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          yearNav(context, '$year', () { app.declYear--; app.refresh(); }, () { app.declYear++; app.refresh(); }),
        ]),
        const SizedBox(height: 10),
        if (rows.isEmpty)
          EmptyNote('Δεν υπάρχουν ενοίκια για το $year.')
        else ...[
          HfTable(
            minWidth: 820,
            headers: const ['Ενοικιαστής', 'Ενοίκιο × μήνες', 'Ενοίκια χρονιάς', 'Μερίδιό μας', 'Εισπράξεις ενοικίου', '+ Παλιές οφειλές'],
            right: const {1, 2, 3, 4, 5},
            rows: [
              for (final r in rows)
                [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(strOf(r.t['name']), style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (truthy(r.t['property'])) Text(strOf(r.t['property']), style: TextStyle(color: c.ink3, fontSize: 13.5)),
                  ]),
                  r.months != 0 ? Text('${r.rents.map(eur).join(' → ')} × ${r.months}', textAlign: TextAlign.right) : Text('χωρίς μίσθωση', style: TextStyle(color: c.ink3)),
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
          Text('«Ενοίκια χρονιάς» = ενοίκιο × μήνες μίσθωσης. «Μερίδιό μας» είναι το ποσό που μας αναλογεί βάσει ποσοστού. Οι εισπράξεις είναι όσα πληρώθηκαν μέσα στη χρονιά (με κόκκινο αν υπολείπονται).',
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
              statusPill(context, '✓ Πληρώθηκε', 'ok'),
              IconButton(tooltip: 'Αναίρεση πληρωμής', visualDensity: VisualDensity.compact, onPressed: () { db.pbPaid(cfg, strOf(b['id']), k, false); app.changed(); }, icon: const Icon(Icons.undo_rounded, size: 18)),
            ] else
              smallBtn(context, '✓ Πληρωμή', () {
                db.pbPaid(cfg, strOf(b['id']), k, true);
                app.changed();
                app.toast('${p['who']}: πληρώθηκε (${eur(numOf(p['amount']))})');
              }, primary: true, color: c.inc),
          ])
        else if (isRest)
          Text('κενό: βαρύνει εμάς${g != 0 ? ' · Γιώργος ${jsNumS(g)}%: ${eur(numOf(p['amount']) * g / 100)}' : ''}', style: TextStyle(color: c.ink3, fontSize: 13.5)),
      ]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in db.powers) ChoiceChip(label: GText('⚡ ${p['name']}'), selected: p['id'] == cfg['id'], onSelected: (_) { app.powerId = strOf(p['id']); app.refresh(); }),
          ActionChip(
            label: const Text('+ Νέος επιμερισμός ΔΕΗ (άλλο ακίνητο)'),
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
            NameText('⚡ ${cfg['name']}'),
            Wrap(spacing: 8, children: [
              smallBtn(context, '+ Νέος λογαριασμός ΔΕΗ', () => openPbill(context, app, cfg), primary: true),
              smallBtn(context, '⚙️ Ρυθμίσεις', () => openPset(context, app, cfg)),
            ]),
          ]),
          const SizedBox(height: 8),
          BoldText(
              'Τρόπος επιμερισμού: <b>${db.pwWho(cfg['meteredTenantId'], strOf(cfg['meteredName']))}</b> πληρώνει όσες kWh δείχνει ο υπομετρητής × την τιμή της kWh, και δημοτικά τέλη για ${numFmt(numOf(cfg['meteredM2']))} τ.μ. από τα ${numFmt(numOf(cfg['totalM2']))}. '
              'Τα υπόλοιπα βαρύνουν: <b>${cfg['restName']}</b>: ${truthy(cfg['restTenantId']) ? 'τα πληρώνει ο/η <b>${db.pwWho(cfg['restTenantId'], '')}</b>' : 'είναι <b>ξενοίκιαστο</b>, τα πληρώνουμε εμείς${g != 0 ? ' (μισά με τον Γιώργο)' : ''}'}.',
              style: TextStyle(color: c.ink2)),
          if (owed > 0.005) Padding(padding: const EdgeInsets.only(top: 10), child: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: c.warnSoft, borderRadius: BorderRadius.circular(14)), child: BoldText('Οφειλές ρεύματος: <b>${eur(owed)}</b>'))),
          const SizedBox(height: 10),
          if (bills.isEmpty)
            const EmptyNote('Δεν υπάρχουν ακόμα λογαριασμοί. Όταν έρθει ο λογαριασμός της ΔΕΗ, πατήστε «+ Νέος λογαριασμός ΔΕΗ» και γράψτε τις kWh, την αξία ρεύματος, τα δημοτικά τέλη και την ένδειξη του υπομετρητή. Ο επιμερισμός υπολογίζεται αυτόματα.')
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
