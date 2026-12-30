// NIKOnomy · «Δραστηριότητα»: η σελίδα, και η γραμμή με τα νέα στην Αρχική
import 'package:flutter/material.dart';

import '../../app/cloud.dart';
import '../../app/state.dart';
import '../../app/sync.dart';
import '../../core/format.dart';
import '../../data/activity.dart';
import '../theme.dart';
import '../widgets.dart';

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
        title: Text(news.length == 1 ? '${sync.cloud.nameNow(a.userId, a.user)}: ${t.what}' : '${news.length} νέα από την ομάδα', style: const TextStyle(fontWeight: FontWeight.w700)),
        sub: news.length == 1 ? t.detail : 'Τελευταίο, ${sync.cloud.nameNow(a.userId, a.user)}: ${t.what}',
        onTap: () => app.go(activityPage.key),
        actions: [smallBtn(context, 'Δείτε τα', () => app.go(activityPage.key), primary: true)],
      ),
    );
  }
}

class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key, required this.app});
  final AppState app;
  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  static const _page = 50;
  AppState get app => widget.app;
  Cloud get cloud => app.cloud!;
  List<Activity> rows = [];
  late final Sync? _sync = app.sync;
  final fresh = <int>{};
  String? user, error;
  bool busy = false, more = true;

  @override
  void initState() {
    super.initState();
    _load();
    _sync?.addListener(_arrived);
  }

  @override
  void dispose() { _sync?.removeListener(_arrived); super.dispose(); }

  /// Ήρθαν νέα όσο είναι ανοιχτή η σελίδα
  void _arrived() {
    if (!busy && user == null && (app.sync?.news.any((a) => !rows.any((r) => r.id == a.id)) ?? false)) _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (busy) return;
    if (user == null) fresh.addAll([for (final a in app.sync?.news ?? const <Activity>[]) a.id]);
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
          if (!a.auto) TextSpan(text: '${a.userId == cloud.userId ? 'Εσείς' : cloud.nameNow(a.userId, a.user)}: ', style: const TextStyle(fontWeight: FontWeight.w800)),
          TextSpan(text: a.auto ? '${t.what[0].toUpperCase()}${t.what.substring(1)}' : t.what),
          if (fresh.contains(a.id)) TextSpan(text: '  νέο', style: TextStyle(color: c.brand, fontWeight: FontWeight.w800, fontSize: 13)),
        ])),
        sub: t.detail.isEmpty ? _when(a.at) : '${_when(a.at)} · ${t.detail}',
      ));
    }
    final admin = cloud.me?.admin ?? false;
    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      Row(children: [
        const Expanded(child: Text('Δραστηριότητα', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800))),
        IconButton(tooltip: 'Ανανέωση', onPressed: busy ? null : () => _load(reset: true), icon: const Icon(Icons.refresh_rounded)),
      ]),
      Text(admin ? 'Κάθε προσθήκη, αλλαγή και διαγραφή, με όνομα και ώρα.' : 'Οι προσθήκες, οι αλλαγές και οι διαγραφές σε όσα βλέπετε.', style: TextStyle(color: c.ink3)),
      const SizedBox(height: 12),
      if (cloud.members.length > 1)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (id, name) in [(null, 'Όλοι'), for (final m in cloud.members) (m.userId, m.userId == cloud.userId ? 'Εσείς' : m.name)])
              ChoiceChip(label: Text(name), selected: user == id, onSelected: busy ? null : (_) { user = id; _load(reset: true); }),
          ]),
        ),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ...list,
          if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(error!, style: TextStyle(color: c.exp, fontWeight: FontWeight.w700))),
          if (busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
          else if (error != null) Align(child: OutlinedButton(onPressed: _load, child: const Text('Δοκιμή ξανά')))
          else if (more) Align(child: TextButton(onPressed: _load, child: const Text('Παλαιότερα')))
          else if (list.isEmpty) const EmptyNote('Δεν υπάρχει κάτι ακόμα.')
          else Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text('Όσα υπήρχαν πριν από τον συγχρονισμό δεν έχουν καταγραφή.', textAlign: TextAlign.center, style: TextStyle(color: c.ink3))),
        ]),
      ),
      if (admin && app.sync != null) NewsChoice(sync: app.sync!),
    ]);
  }
}

/// Ο admin διαλέγει για ποιες ενότητες ειδοποιείται
class NewsChoice extends StatelessWidget {
  const NewsChoice({super.key, required this.sync});
  final Sync sync;
  @override
  Widget build(BuildContext context) => Panel(
        title: '🔔 Ειδοποιήσεις',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Να ειδοποιούμαι όταν οι άλλοι περνούν κάτι σε:', style: TextStyle(color: context.hf.ink3)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (k, _, label) in newsSections) FilterChip(label: Text(label), selected: sync.newsOn(k), onSelected: (v) => sync.setNewsOn(k, v)),
          ]),
        ]),
      );
}
