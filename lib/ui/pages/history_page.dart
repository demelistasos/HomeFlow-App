// HomeFlow · Σελίδα «Ιστορικό χρόνων» (history.js): πίνακας και γράφημα, από το παλιό Excel και τις κινήσεις
import 'package:flutter/material.dart';
import '../exports.dart';

import '../../app/state.dart';
import '../../core/format.dart';
import '../../data/phase4.dart';
import '../charts.dart';
import '../theme.dart';
import '../widgets.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final rows = app.db!.historyRows();
    const items = [TabItem('table', 'Πίνακας', icon: '📋'), TabItem('chart', 'Γράφημα', icon: '📊')];
    final tab = items.any((i) => i.k == app.tabs['history']) ? app.tabs['history']! : 'table';
    final rev = rows.reversed.toList();
    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      pageHead(context, const GText('Ιστορικό χρόνων'), [smallBtn(context, '📊 Excel', () => exportSummary(app))]),
      HfTabs(items: items, current: tab, onSelect: (k) => app.setTab('history', k)),
      if (tab == 'chart')
        Panel(
          title: 'Έσοδα και έξοδα ανά χρονιά',
          child: rows.isEmpty
              ? const EmptyNote('Δεν υπάρχουν ακόμα χρονιές.')
              : BarChart(
                  labels: [for (final r in rows) rows.length > 16 ? "'${'${r.y}'.substring(2)}" : '${r.y}'],
                  tipHead: (i) => '${rows[i].y}',
                  fmt: eur0,
                  series: [ChartSeries('Έσοδα', [for (final r in rows) r.i], c.inc), ChartSeries('Έξοδα', [for (final r in rows) r.e], c.exp)],
                  onTap: (i) => app.gotoYear(rows[i].y),
                ),
        )
      else
        Panel(
          padding: const EdgeInsets.all(10),
          child: HfTable(
            headers: const ['Χρονιά', 'Έσοδα', 'Έξοδα', 'Διαφορά', 'Πηγή'],
            right: const {1, 2, 3},
            minWidth: 620,
            onTap: (i) => app.gotoYear(rev[i].y),
            rows: [
              for (final r in rev)
                [
                  Text('${r.y}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  r.i != null ? Text(eur0(r.i), style: TextStyle(color: c.inc)) : Text('—', style: TextStyle(color: c.ink3)),
                  r.e != null ? Text(eur0(r.e), style: TextStyle(color: c.exp)) : Text('—', style: TextStyle(color: c.ink3)),
                  r.i != null && r.e != null
                      ? Text(eur0(r.i! - r.e!), style: TextStyle(fontWeight: FontWeight.w800, color: r.i! - r.e! < 0 ? c.exp : c.brand))
                      : const Text(''),
                  Text(r.src == 'Excel' ? 'Σύνολα από το παλιό Excel' : 'Καταχωρήσεις', style: TextStyle(color: c.ink3)),
                ],
            ],
          ),
        ),
      if (rev.any((r) => r.src == 'Excel')) Text('«—» σημαίνει ότι το παλιό Excel δεν είχε αυτό το σύνολο για εκείνη τη χρονιά.', style: TextStyle(color: c.ink3, fontSize: 14)),
    ]);
  }
}
