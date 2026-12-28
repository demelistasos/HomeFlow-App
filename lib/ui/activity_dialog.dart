// NIKOnomy · «Ποιος έκανε τι»: η λίστα, και η γραμμή με τα νέα στην Αρχική
import 'package:flutter/material.dart';

import '../app/cloud.dart';
import '../app/state.dart';
import '../app/sync.dart';
import '../core/format.dart';
import '../data/activity.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> openActivity(BuildContext context, AppState app) =>
    showDialog<void>(context: context, animationStyle: motionStyle(context), builder: (_) => ActivityDialog(app: app));

String _when(DateTime d) => '${pad(d.hour)}:${pad(d.minute)}';
String _dayTitle(DateTime d) {
  final day = dayStr(d), today = todayStr();
  return day == today ? 'Σήμερα' : day == shiftDay(today, -1) ? 'Χθες' : '${weekdays[jsWeekday(d)]} ${shortDate(day)}';
}

/// Αρχική: «Μαρία: πρόσθεσε έξοδο», μέχρι να τα δει ο admin
class NewsStrip extends StatelessWidget {
  const NewsStrip({super.key, required this.app, required this.sync});
  final AppState app;
  final Sync sync;
  @override
  Widget build(BuildContext context) {
    final news = sync.news, a = news.first, t = describe(a, app.db!)!;
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: RowItem(
        icon: t.icon,
        title: Text(news.length == 1 ? '${a.user}: ${t.what}' : '${news.length} νέα από την οικογένεια', style: const TextStyle(fontWeight: FontWeight.w700)),
        sub: news.length == 1 ? t.detail : 'Τελευταίο, ${a.user}: ${t.what}',
        onTap: () => openActivity(context, app),
        actions: [smallBtn(context, 'Δείτε τα', () => openActivity(context, app), primary: true)],
      ),
    );
  }
}

class ActivityDialog extends StatefulWidget {
  const ActivityDialog({super.key, required this.app});
  final AppState app;
  @override
  State<ActivityDialog> createState() => _ActivityDialogState();
}

class _ActivityDialogState extends State<ActivityDialog> {
  static const _page = 50;
  AppState get app => widget.app;
  Cloud get cloud => app.cloud!;
  List<Activity> rows = [];
  Set<int> fresh = {};
  String? user, error;
  bool busy = false, more = true;

  @override
  void initState() {
    super.initState();
    fresh = {for (final a in app.sync?.news ?? const <Activity>[]) a.id};
    _load();
  }

  Future<void> _load({bool reset = false}) async {
    if (busy) return;
    setState(() { busy = true; error = null; if (reset) { rows = []; more = true; } });
    try {
      final got = await cloud.activity(cloud.familyId!, before: rows.lastOrNull?.id, user: user, limit: _page);
      if (!mounted) return;
      rows = [...rows, ...got];
      more = got.length == _page;
      if (user == null) app.sync?.newsSeen();
    } catch (e) {
      error = cloudError(e);
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final list = <Widget>[];
    String? day;
    for (final a in rows) {
      final t = describe(a, app.db!);
      if (t == null) continue;
      final d = _dayTitle(a.at);
      if (d != day) { list.add(Padding(padding: const EdgeInsets.only(top: 12, bottom: 2), child: Text(d, style: TextStyle(color: c.ink3, fontWeight: FontWeight.w700)))); day = d; }
      list.add(RowItem(
        icon: t.icon,
        title: Text.rich(TextSpan(children: [
          if (!a.auto) TextSpan(text: '${a.userId == cloud.userId ? 'Εσείς' : a.user}: ', style: const TextStyle(fontWeight: FontWeight.w800)),
          TextSpan(text: a.auto ? '${t.what[0].toUpperCase()}${t.what.substring(1)}' : t.what),
          if (fresh.contains(a.id)) TextSpan(text: '  νέο', style: TextStyle(color: c.brand, fontWeight: FontWeight.w800, fontSize: 13)),
        ])),
        sub: t.detail.isEmpty ? _when(a.at) : '${_when(a.at)} · ${t.detail}',
      ));
    }
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 760),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Expanded(child: Text('Ποιος έκανε τι', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
              IconButton(tooltip: 'Κλείσιμο', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
            ]),
            if (cloud.members.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final (id, name) in [(null, 'Όλοι'), for (final m in cloud.members) (m.userId, m.userId == cloud.userId ? 'Εσείς' : m.name)])
                    ChoiceChip(label: Text(name), selected: user == id, onSelected: busy ? null : (_) { user = id; _load(reset: true); }),
                ]),
              ),
            Expanded(
              child: ListView(children: [
                ...list,
                if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(error!, style: TextStyle(color: c.exp, fontWeight: FontWeight.w700))),
                if (busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
                else if (error != null) Align(child: OutlinedButton(onPressed: _load, child: const Text('Δοκιμή ξανά')))
                else if (more) Align(child: TextButton(onPressed: _load, child: const Text('Παλαιότερα')))
                else if (list.isEmpty) const EmptyNote('Δεν υπάρχει κάτι ακόμα.')
                else Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text('Όσα υπήρχαν πριν από τον συγχρονισμό δεν έχουν καταγραφή.', textAlign: TextAlign.center, style: TextStyle(color: c.ink3))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
