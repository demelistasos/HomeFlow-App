// NIKOnomy · Ρυθμίσεις → Οικογένεια: λογαριασμός, μέλη, προσκλήσεις
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cloud.dart';
import '../../app/state.dart';
import '../../app/sync.dart';
import '../../core/format.dart';
import '../../data/tx.dart';
import '../theme.dart';
import '../widgets.dart';

String _sees(bool all) => all ? 'Βλέπει όλα' : 'Βλέπει μόνο όσα περνάει';

class FamilyPanel extends StatefulWidget {
  const FamilyPanel({super.key, required this.app, required this.cloud});
  final AppState app;
  final Cloud cloud;
  @override
  State<FamilyPanel> createState() => _FamilyPanelState();
}

class _FamilyPanelState extends State<FamilyPanel> {
  Cloud get cloud => widget.cloud;
  final email = TextEditingController(), pass = TextEditingController(), myName = TextEditingController(), family = TextEditingController(), person = TextEditingController(), code = TextEditingController();
  bool newAccount = true, joining = false, inviteAll = false, busy = false;
  String? msg, lastCode;

  @override
  void initState() {
    super.initState();
    if (cloud.signedIn) cloud.refresh();
  }

  @override
  void dispose() {
    for (final c in [email, pass, myName, family, person, code]) { c.dispose(); }
    super.dispose();
  }

  /// Τρέχει μια ενέργεια με τα κουμπιά κλειστά και δείχνει το μήνυμα, αν γύρισε κάποιο
  Future<bool> _do(Future<String?> Function() f) async {
    if (busy) return false;
    setState(() { busy = true; msg = null; });
    final e = await f();
    if (mounted) setState(() { busy = false; msg = e; });
    return e == null;
  }

  Future<bool> _ask(String title, String text, String ok) async =>
      await showDialog<bool>(
        context: context, animationStyle: motionStyle(context),
        builder: (ctx) => AlertDialog(title: Text(title), content: Text(text), actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ακύρωση')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ok)),
        ]),
      ) ?? false;

  Widget _field(TextEditingController ctl, String label, {bool hide = false, TextInputType? type, List<String>? auto, int max = 60, VoidCallback? onDone}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: ctl, obscureText: hide, keyboardType: type, autofillHints: auto, maxLength: max, enableSuggestions: !hide, autocorrect: false,
          decoration: InputDecoration(labelText: label, counterText: ''),
          onSubmitted: (_) => onDone?.call(),
        ),
      );

  Widget _two(String a, String b, bool first, ValueChanged<bool> set) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          ChoiceChip(label: Text(a), selected: first, onSelected: (_) => set(true)),
          ChoiceChip(label: Text(b), selected: !first, onSelected: (_) => set(false)),
        ]),
      );

  Widget _message(Hf c) => msg == null ? const SizedBox() : Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(msg!, style: TextStyle(color: cloud.waitsForEmail ? c.ink : c.exp, fontWeight: FontWeight.w700)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([cloud, widget.app.sync]),
        builder: (context, _) {
          final c = context.hf;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!cloud.signedIn) cloud.hasSession ? _loading(c) : _account(c)
            else if (!cloud.loaded) _loading(c)
            else if (cloud.familyId == null) _start(c)
            else ...[
              if (widget.app.sync case final sync?) ...[_sync(c, sync), if (sync.on) _activity(c, sync)],
              _members(c), if (cloud.me?.admin ?? false) _invites(c),
            ],
            if (cloud.hasSession) _signedIn(c),
          ]);
        },
      );

  Widget _box(Widget child) => Align(alignment: Alignment.centerLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: child));

  // ---------- σύνδεση ----------
  Widget _account(Hf c) {
    void go() {
      if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(email.text.trim())) { setState(() => msg = 'Γράψτε το email σας.'); return; }
      if (newAccount && pass.text.length < 8) { setState(() => msg = 'Ο κωδικός θέλει τουλάχιστον 8 χαρακτήρες.'); return; }
      _do(() => newAccount ? cloud.signUp(email.text, pass.text) : cloud.signIn(email.text, pass.text)).then((ok) { if (ok) pass.clear(); });
    }
    return Panel(
      title: '👪 Οικογένεια',
      child: _box(AutofillGroup(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Με λογαριασμό, κάθε μέλος της οικογένειας περνάει τα δικά του έσοδα και έξοδα στα ίδια οικονομικά.', style: TextStyle(color: c.ink3)),
        const SizedBox(height: 12),
        _two('Νέος λογαριασμός', 'Έχω λογαριασμό', newAccount, (v) => setState(() { newAccount = v; msg = null; })),
        _field(email, 'Email', type: TextInputType.emailAddress, auto: const [AutofillHints.email], max: 200),
        _field(pass, newAccount ? 'Κωδικός (τουλάχιστον 8 χαρακτήρες)' : 'Κωδικός', hide: true, auto: [newAccount ? AutofillHints.newPassword : AutofillHints.password], max: 72, onDone: go),
        _message(c),
        FilledButton(onPressed: busy ? null : go, child: Text(busy ? 'Λίγο ακόμα…' : newAccount ? 'Δημιουργία λογαριασμού' : 'Σύνδεση')),
      ]))),
    );
  }

  Widget _loading(Hf c) => Panel(
        title: '👪 Οικογένεια',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _message(c),
          Text('Δεν έχουν έρθει ακόμα τα στοιχεία της οικογένειας.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: busy ? null : () => _do(cloud.refresh), child: Text(busy ? 'Λίγο ακόμα…' : 'Δοκιμή ξανά')),
        ]),
      );

  // ---------- νέα οικογένεια ή κωδικός ----------
  Widget _start(Hf c) {
    void go() {
      if (myName.text.trim().isEmpty) { setState(() => msg = 'Γράψτε το όνομά σας.'); return; }
      if ((joining ? code : family).text.trim().isEmpty) { setState(() => msg = joining ? 'Γράψτε τον κωδικό πρόσκλησης.' : 'Γράψτε ένα όνομα για την οικογένεια.'); return; }
      _do(() => joining ? cloud.join(code.text, myName.text) : cloud.createFamily(family.text, myName.text));
    }
    return Panel(
      title: '👪 Οικογένεια',
      child: _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _two('Νέα οικογένεια', 'Έχω κωδικό πρόσκλησης', !joining, (v) => setState(() { joining = !v; msg = null; })),
        Text(joining ? 'Τον κωδικό τον δίνει ο διαχειριστής της οικογένειας.' : 'Θα είστε ο διαχειριστής: βλέπετε όλα, προσκαλείτε μέλη και ορίζετε τι βλέπει το καθένα.', style: TextStyle(color: c.ink3)),
        const SizedBox(height: 12),
        _field(myName, 'Το όνομά σας', max: 40),
        if (joining) _field(code, 'Κωδικός πρόσκλησης', max: 20, onDone: go) else _field(family, 'Όνομα οικογένειας', onDone: go),
        _message(c),
        FilledButton(onPressed: busy ? null : go, child: Text(busy ? 'Λίγο ακόμα…' : joining ? 'Είσοδος στην οικογένεια' : 'Δημιουργία οικογένειας')),
      ])),
    );
  }

  // ---------- συγχρονισμός ----------
  String _count(int n) => n == 1 ? '1 κίνηση' : '$n κινήσεις';

  Future<void> _startSync(Sync sync) => _do(() async {
        final List<CloudRecord> rows;
        try { rows = await sync.look(); } catch (e) { return cloudError(e); }
        if (!mounted) return null;
        final mine = _count(widget.app.db!.transactions.length);
        if (rows.any((r) => !r.deleted)) {
          if (await _ask('Τα οικονομικά της οικογένειας', 'Σε αυτή τη συσκευή θα φαίνονται πια τα οικονομικά της οικογένειας.\n\nΌσα έχει τώρα η συσκευή ($mine) δεν ανεβαίνουν. Μένουν σε αντίγραφο και μπορείτε να τα ξαναφέρετε.', 'Συνέχεια')) await sync.startFrom(rows);
        } else if (!(cloud.me?.admin ?? false)) {
          return 'Ο διαχειριστής δεν έχει ξεκινήσει ακόμα τον συγχρονισμό. Ξαναδοκιμάστε μόλις τον ξεκινήσει.';
        } else if (await _ask('Ανέβασμα στην οικογένεια', 'Τα οικονομικά αυτής της συσκευής ($mine) θα γίνουν τα κοινά της οικογένειας. Θα αποθηκευτούν και στον διακομιστή, και κάθε μέλος θα βλέπει όσα ορίζετε.\n\nΤα συνημμένα αρχεία μένουν μόνο σε αυτή τη συσκευή.', 'Ανέβασμα')) {
          await sync.startUpload();
        }
        return null;
      });

  Future<void> _stopSync(Sync sync) async {
    final r = await showDialog<int>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => AlertDialog(
        title: const Text('Διακοπή σε αυτή τη συσκευή'),
        content: Text('Οι άλλες συσκευές συνεχίζουν κανονικά.${sync.waiting > 0 ? ' Όσες αλλαγές δεν έχουν σταλεί ακόμα θα μείνουν μόνο εδώ.' : ''}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Ακύρωση')),
          if (sync.hasBefore) OutlinedButton(onPressed: () => Navigator.pop(ctx, 1), child: const Text('Διακοπή και επαναφορά όσων είχε πριν')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 0), child: const Text('Διακοπή')),
        ],
      ),
    );
    if (r == 0) sync.stop();
    if (r == 1) await _do(sync.stopAndRestore);
  }

  Widget _sync(Hf c, Sync sync) {
    final n = sync.status == SyncStatus.ok ? 0 : sync.waiting, t = sync.lastOk;
    final waits = n == 0 ? '' : n == 1 ? ' Μία αλλαγή περιμένει να σταλεί.' : ' $n αλλαγές περιμένουν να σταλούν.';
    final text = switch (sync.status) {
      SyncStatus.off => 'Ξεκινήστε τον για να φαίνονται τα ίδια οικονομικά σε όλες τις συσκευές της οικογένειας.',
      SyncStatus.ok => 'Όλα είναι ενημερωμένα${t == null ? '' : ' (${pad(t.hour)}:${pad(t.minute)})'}.',
      SyncStatus.working => 'Γίνεται συγχρονισμός…',
      SyncStatus.offline => 'Δεν υπάρχει ίντερνετ. Συνεχίστε κανονικά, θα συγχρονιστεί μόνο του.$waits',
      SyncStatus.error => 'Δεν ολοκληρώθηκε. Θα ξαναδοκιμάσει μόνο του.$waits',
      SyncStatus.signedOut => 'Η συσκευή συγχρονιζόταν με άλλον λογαριασμό. Διακόψτε τον συγχρονισμό για να ξεκινήσετε με αυτόν.',
      SyncStatus.manyDeletes => 'Από αυτή τη συσκευή λείπουν ${sync.deletes} εγγραφές. Να σβηστούν για όλη την οικογένεια;',
    };
    return Panel(
      title: 'Συγχρονισμός',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: TextStyle(color: sync.status == SyncStatus.manyDeletes ? c.exp : c.ink3)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (!sync.on) FilledButton(onPressed: busy ? null : () => _startSync(sync), child: Text(busy ? 'Λίγο ακόμα…' : 'Έναρξη σε αυτή τη συσκευή'))
          else if (sync.status == SyncStatus.manyDeletes) ...[
            FilledButton(onPressed: busy ? null : () => _do(() async { await sync.undoDeletes(); return null; }), child: const Text('Όχι, να ξανάρθουν')),
            OutlinedButton(onPressed: busy ? null : () => _do(() async { await sync.confirmDeletes(); return null; }), child: const Text('Ναι, να σβηστούν')),
          ] else ...[
            if (sync.status != SyncStatus.signedOut) OutlinedButton(onPressed: busy ? null : () => _do(() async { await sync.now(); return null; }), child: const Text('Συγχρονισμός τώρα')),
            TextButton(onPressed: busy ? null : () => _stopSync(sync), child: const Text('Διακοπή σε αυτή τη συσκευή')),
          ],
        ]),
      ]),
    );
  }

  // ---------- δραστηριότητα ----------
  Widget _activity(Hf c, Sync sync) => Panel(
        title: 'Δραστηριότητα',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Τι πρόσθεσε, άλλαξε ή διέγραψε το κάθε μέλος. Είναι και στο μενού.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: () => widget.app.go(activityPage.key), child: Text(sync.news.isEmpty ? 'Άνοιγμα' : 'Άνοιγμα (${sync.news.length} νέα)')),
        ]),
      );

  // ---------- πρόσωπα: με λογαριασμό και χωρίς ----------
  AppState get app => widget.app;
  void _savePersons(List<String> l) { app.db!.settings['persons'] = l; app.changed(); setState(() {}); }

  void _addPerson() {
    final n = person.text.trim().replaceAll(',', ' ');
    if (n.isEmpty) return;
    if (app.persons.any((p) => normS(p) == normS(n))) { app.toast('Το όνομα «$n» υπάρχει ήδη.'); return; }
    person.clear();
    _savePersons([...app.savedPersons, n]);
  }

  /// Με ποιο όνομα φαίνεται το μέλος στις κινήσεις
  Future<void> _pickName(Member m) async {
    final now = app.memberPersons[m.userId];
    final v = await showDialog<String>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => SimpleDialog(title: Text('Ποιος είναι στις κινήσεις ο λογαριασμός «${m.name}»;'), children: [
        for (final p in {m.name, ...app.savedPersons})
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, p), child: Text(p, style: TextStyle(fontSize: 17, fontWeight: p == now ? FontWeight.w800 : FontWeight.w500))),
      ]),
    );
    if (v == null) return;
    app.db!.settings['memberPersons'] = {...(app.db!.settings['memberPersons'] as Map?) ?? const {}, m.userId: v};
    app.changed();
    if (mounted) setState(() {});
  }

  Future<void> _removeMember(Member m) async {
    if (!await _ask('Αφαίρεση μέλους', 'Ο λογαριασμός «${m.name}» δεν θα βλέπει πια την οικογένεια. Όσα έχει περάσει μένουν, και το όνομα μένει στα πρόσωπα χωρίς λογαριασμό.', 'Αφαίρεση')) return;
    final name = app.memberPersons[m.userId] ?? m.name;
    if (!await _do(() => cloud.remove(m)) || app.savedPersons.contains(name)) return;
    _savePersons([...app.savedPersons, name]);
  }

  Widget _members(Hf c) {
    final iAmAdmin = cloud.me?.admin ?? false, names = app.memberPersons;
    final others = [for (final p in app.savedPersons) if (!names.containsValue(p)) p];
    return Panel(
      title: '👪 ${cloud.familyName}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Αυτά τα ονόματα διαλέγετε στο «Για ποιον» κάθε κίνησης. Σε νέο έσοδο ή έξοδο μπαίνει μόνο του το δικό σας.', style: TextStyle(color: c.ink3)),
        const SizedBox(height: 8),
        _message(c),
        for (final m in cloud.members)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.userId == cloud.userId ? '${m.name} (εσείς)' : m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${m.admin ? 'Διαχειριστής' : _sees(m.seesAll)}${names[m.userId] == m.name ? '' : ' · στις κινήσεις: ${names[m.userId]}'}', style: TextStyle(color: c.ink3)),
              ])),
              if (iAmAdmin && (!m.admin || app.savedPersons.isNotEmpty))
                PopupMenuButton<String>(
                  tooltip: 'Επιλογές για ${m.name}',
                  enabled: !busy,
                  onSelected: (v) => switch (v) {
                    'name' => _pickName(m),
                    'remove' => _removeMember(m),
                    _ => _do(() => cloud.setSeesAll(m, v == 'all')),
                  },
                  itemBuilder: (_) => [
                    if (!m.admin) ...[
                      for (final all in [true, false]) CheckedPopupMenuItem(value: all ? 'all' : 'own', checked: m.seesAll == all, child: Text(_sees(all))),
                      const PopupMenuDivider(),
                    ],
                    if (app.savedPersons.isNotEmpty) const PopupMenuItem(value: 'name', child: Text('Όνομα στις κινήσεις…')),
                    if (!m.admin) const PopupMenuItem(value: 'remove', child: Text('Αφαίρεση από την οικογένεια')),
                  ],
                ),
            ]),
          ),
        if (iAmAdmin || others.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('Χωρίς λογαριασμό', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Π.χ. παιδιά ή παππούδες, για έσοδα και έξοδα που τους αφορούν.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in others)
              Chip(label: Text(p), deleteButtonTooltipMessage: 'Αφαίρεση: $p', onDeleted: !iAmAdmin ? null : () {
                final was = app.savedPersons;
                _savePersons([for (final x in was) if (x != p) x]);
                app.toast('Το όνομα «$p» βγήκε από τις επιλογές. Όσες κινήσεις το έχουν μένουν όπως είναι.', undo: () => _savePersons(was));
              }),
          ]),
        ],
        if (iAmAdmin) ...[
          const SizedBox(height: 10),
          _box(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _field(person, 'Νέο όνομα', max: 40, onDone: _addPerson)),
            const SizedBox(width: 8),
            Padding(padding: const EdgeInsets.only(top: 6), child: OutlinedButton(onPressed: _addPerson, child: const Text('Προσθήκη'))),
          ])),
        ],
      ]),
    );
  }

  // ---------- προσκλήσεις ----------
  Widget _invites(Hf c) => Panel(
        title: 'Πρόσκληση',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Φτιάξτε έναν κωδικό και στείλτε τον στο μέλος που θέλετε. Ισχύει για ένα άτομο και για 7 μέρες.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 12),
          _two(_sees(false), _sees(true), !inviteAll, (v) => setState(() => inviteAll = !v)),
          FilledButton(
            onPressed: busy ? null : () => _do(() async {
              final r = await cloud.invite(seesAll: inviteAll);
              lastCode = r.code ?? lastCode;
              return r.error;
            }),
            child: const Text('Νέος κωδικός'),
          ),
          if (lastCode != null) ...[
            const SizedBox(height: 14),
            Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SelectableText(lastCode!, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 2)),
              OutlinedButton(onPressed: () { Clipboard.setData(ClipboardData(text: lastCode!)); widget.app.toast('Ο κωδικός αντιγράφηκε.'); }, child: const Text('Αντιγραφή')),
            ]),
            Text('Στείλτε τον τώρα, δεν θα ξαναφανεί.', style: TextStyle(color: c.ink3)),
          ],
          for (final i in cloud.invites)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                Expanded(child: Text('Ανοιχτή ως ${i.expires.day}/${i.expires.month} · ${_sees(i.seesAll)}')),
                TextButton(onPressed: busy ? null : () => _do(() async { lastCode = null; return cloud.cancelInvite(i); }), child: const Text('Ακύρωση')),
              ]),
            ),
        ]),
      );

  // ---------- ο λογαριασμός μου ----------
  Widget _signedIn(Hf c) {
    final me = cloud.me;
    return Panel(
      child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('Συνδεδεμένος λογαριασμός: ${cloud.email ?? ''}', style: TextStyle(color: c.ink3)),
        OutlinedButton(onPressed: busy ? null : () => _do(cloud.signOut), child: const Text('Αποσύνδεση')),
        if (me != null && !me.admin)
          TextButton(
            onPressed: busy ? null : () async {
              if (await _ask('Αποχώρηση', 'Δεν θα βλέπετε πια την οικογένεια. Όσα έχετε περάσει μένουν σε αυτήν.', 'Αποχώρηση')) await _do(() => cloud.remove(me));
            },
            child: const Text('Αποχώρηση από την οικογένεια'),
          ),
      ]),
    );
  }
}
