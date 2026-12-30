// HomeFlow · Σελίδα «Χωράφι» (field.js)
import 'package:flutter/material.dart';
import '../exports.dart';

import '../../app/state.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../data/model.dart';
import '../../data/phase3.dart';
import '../forms.dart';
import '../forms3.dart';
import '../theme.dart';
import '../widgets.dart';

class FieldPage extends StatelessWidget {
  const FieldPage({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    final y = now.year;
    final cur = db.fieldYearInfo(y), rate = db.fieldRate();
    final est = round2(cur.hours * rate);
    final years = db.fieldYears();
    final items = [TabItem('now', 'Ποτίσματα $y', icon: '💧', count: cur.ws.length), TabItem('years', 'Όλες οι χρονιές', icon: '📅', count: years.length)];
    final tab = items.any((i) => i.k == app.tabs['field']) ? app.tabs['field']! : 'now';
    double run = 0;
    final ws = [for (final w in cur.ws) (w: w, run: run += numOf(w['hours']))].reversed.toList();
    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      pageHead(context, const GText('🌱 Χωράφι'), [
        smallBtn(context, '💧 Νέο πότισμα', () => openWater(context, app), primary: true),
        smallBtn(context, '💶 Πληρωμή ποτίσματος', () => openFieldPay(context, app), primary: true, color: c.exp),
        smallBtn(context, '📊 Excel', () => exportSummary(app)),
      ]),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text('Για κάθε πότισμα πατάτε «Νέο πότισμα» και γράφετε τις ώρες. Στο τέλος της σεζόν πατάτε «Πληρωμή ποτίσματος» και το ποσό καταχωρείται στα έξοδα, στην κατηγορία «${db.catName(db.fieldCatId())}».',
            style: TextStyle(color: c.ink3)),
      ),
      Wrap(spacing: 12, children: [
        StatCard(label: 'Ώρες πότισμα $y', value: hrs(cur.hours), sub: '${cur.ws.length} ποτίσματα'),
        StatCard(label: 'Εκτιμώμενο κόστος', value: eur(est), color: c.exp, sub: rate != 0 ? 'με ${numFmt(rate)} € την ώρα (όσο πέρσι)' : 'Δεν υπάρχει προηγούμενη πληρωμή'),
        StatCard(label: 'Πληρωμή $y', value: cur.paid != 0 ? '✓ ${eur(cur.paid)}' : cur.hours != 0 ? 'Εκκρεμεί' : '—', color: cur.paid != 0 ? c.inc : c.exp),
      ]),
      HfTabs(items: items, current: tab, onSelect: (k) => app.setTab('field', k)),
      if (tab == 'now')
        Panel(
          child: ws.isEmpty
              ? const EmptyNote('Δεν υπάρχουν ακόμα ποτίσματα φέτος.')
              : HfTable(
                  headers: const ['Ημερομηνία', 'Ώρες', 'Αθροιστικά', ''],
                  right: const {1, 2, 3},
                  rows: [
                    for (final x in ws)
                      [
                        Text(shortDate(strOf(x.w['date']))),
                        Text(hrs(numOf(x.w['hours'])), style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text(hrs(x.run), style: TextStyle(color: c.ink3)),
                        if (db.isLocked(x.w)) const SizedBox() else IconButton(
                          tooltip: 'Διαγραφή',
                          onPressed: () async {
                            if (!await confirmBox(context, 'Να διαγραφεί το πότισμα της ${shortDate(strOf(x.w['date']))};', ok: 'Διαγραφή', danger: true)) return;
                            db.deleteWater(strOf(x.w['id']));
                            app.changed();
                          },
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                      ],
                  ],
                ),
        )
      else
        Panel(
          child: HfTable(
            minWidth: 520,
            headers: const ['Χρονιά', 'Ποτίσματα', 'Ώρες', 'Πληρωμή', '€ την ώρα'],
            right: const {1, 2, 3, 4},
            rows: [
              for (final yy in years)
                (() {
                  final r = db.fieldYearInfo(yy);
                  return <Widget>[
                    Text('$yy', style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text('${r.ws.length}'),
                    Text(hrs(r.hours)),
                    r.paid != 0 ? Text(eur(r.paid)) : Text('απλήρωτο', style: TextStyle(color: c.exp)),
                    Text(r.paid != 0 && r.hours != 0 ? numFmt(r.paid / r.hours) : '', style: TextStyle(color: c.ink3)),
                  ];
                })(),
            ],
          ),
        ),
    ]);
  }
}
