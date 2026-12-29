// HomeFlow · Ρυθμίσεις (εμφάνιση και πρόσωπα, PIN, κατηγορίες, τα δεδομένα μου, έκδοση)
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../app/state.dart';
import '../../core/format.dart';
import '../../core/pin.dart' as pin;
import '../../data/db.dart';
import '../../data/reminders.dart';
import '../../data/storage.dart';
import '../forms3.dart';
import '../notice_panel.dart';
import '../theme.dart';
import '../exports.dart';
import '../feedback.dart';
import '../files.dart';
import '../update_ui.dart';
import '../widgets.dart';
import 'categories_panel.dart';
import 'family_panel.dart';
import 'start_screens.dart' show syncedText;


class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final cloud = app.cloud;
    final items = [
      const TabItem('general', 'Εμφάνιση & πρόσωπα', icon: '🎨'),
      if (cloud != null) const TabItem('family', 'Οικογένεια', icon: '👪'),
      const TabItem('exp', 'Κατηγορίες εξόδων', icon: '📂'),
      const TabItem('inc', 'Κατηγορίες εσόδων', icon: '💶'),
      const TabItem('data', 'Τα δεδομένα μου', icon: '💾'),
      const TabItem('version', 'Έκδοση', icon: '🔄'),
    ];
    final cur = items.any((i) => i.k == app.tabs['settings']) ? app.tabs['settings']! : 'general';
    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      const Text('Ρυθμίσεις', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      HfTabs(items: items, current: cur, onSelect: (k) => app.setTab('settings', k)),
      ...switch (cur) {
        'data' => _data(context),
        'version' => _version(context),
        'family' => [FamilyPanel(app: app, cloud: cloud!)],
        'exp' => [CategoriesPanel(app: app, type: 'expense')],
        'inc' => [CategoriesPanel(app: app, type: 'income')],
        _ => _general(context),
      },
    ]);
  }

  // ---------- Εμφάνιση & PIN ----------
  List<Widget> _general(BuildContext context) {
    final c = context.hf;
    final pinCfg = app.pinCfg;
    final lockMin = pinCfg == null ? 0 : (pinCfg['autoLock'] == true ? (pinCfg['lockMin'] as num? ?? 15).toInt() : 0);
    Widget chip(String label, bool sel, VoidCallback onTap) => ChoiceChip(label: GText(label), selected: sel, onSelected: (_) => onTap());
    return [
      Panel(
        title: '🎨 Εμφάνιση',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (k, l) in [('light', '☀️ Φωτεινή'), ('dark', '🌙 Σκούρα'), ('auto', '🖥️ Αυτόματα')]) chip(l, app.themePref == k, () => app.setTheme(k)),
          ]),
          const SizedBox(height: 16),
          Text('Μέγεθος γραμμάτων', style: TextStyle(fontWeight: FontWeight.w700, color: c.ink2)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (v, l) in fontScales) chip(l, (app.fontScale - v).abs() < .01, () => app.setFontScale(v)),
          ]),
          const SizedBox(height: 12),
          // ListTile χρειάζεται δική του επιφάνεια πάνω στη διάφανη κάρτα
          Material(type: MaterialType.transparency, child: Column(children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: app.reduceMotion,
            onChanged: app.setReduceMotion,
            title: const Text('Λιγότερη κίνηση', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Τα παράθυρα ανοίγουν και κλείνουν χωρίς κίνηση. Ισχύει μόνο σε αυτή τη συσκευή.', style: TextStyle(color: c.ink3)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: app.solidLook,
            onChanged: app.setSolidLook,
            title: const Text('Λιγότερη διαφάνεια', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Συμπαγείς κάρτες αντί για διάφανες, για πιο ευανάγνωστα γράμματα. Ισχύει μόνο σε αυτή τη συσκευή.', style: TextStyle(color: c.ink3)),
          ),
          ])),
        ]),
      ),
      Panel(
        title: '👋 Προσφώνηση',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Το όνομα στον χαιρετισμό της αρχικής οθόνης («Καλημέρα, …»). Αφήστε το κενό για χαιρετισμό χωρίς όνομα.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 8),
          SaveField(
            width: 280,
            hint: 'π.χ. Νίκο',
            value: app.callMe,
            onSave: (v) {
              app.db!.settings['callMe'] = v.trim();
              app.changed();
              app.toast(v.trim().isNotEmpty ? 'Προσφώνηση: «${v.trim()}».' : 'Χαιρετισμός χωρίς όνομα.');
            },
          ),
        ]),
      ),
      Panel(
        title: '👪 Πρόσωπα',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(app.memberPersons.isEmpty ? 'Οι επιλογές στο πεδίο «Για ποιον» της καταχώρησης. Χωρίστε με κόμμα.' : 'Τα πρόσωπα και οι λογαριασμοί της οικογένειας είναι μαζί, σε μία λίστα.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 8),
          if (app.memberPersons.isNotEmpty) OutlinedButton(onPressed: () => app.setTab('settings', 'family'), child: const Text('Άνοιγμα της λίστας'))
          else SaveField(
            value: [for (final p in (app.db!.settings['persons'] as List?) ?? const []) strOf(p)].join(', '),
            onSave: (v) {
              app.db!.settings['persons'] = v.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
              app.changed();
              app.toast('Τα πρόσωπα αποθηκεύτηκαν.');
            },
          ),
        ]),
      ),
      Panel(
        title: '🪙 Τρόποι πληρωμής',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Οι επιλογές στο πεδίο «Τρόπος πληρωμής» της καταχώρησης, π.χ. Μετρητά, Κάρτα, IRIS, Πάγια εντολή. Χωρίστε με κόμμα.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 8),
          SaveField(
            value: [for (final m in (app.db!.settings['methods'] as List?) ?? const []) strOf(m)].join(', '),
            onSave: (v) {
              app.db!.settings['methods'] = v.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
              app.changed();
              app.toast('Οι τρόποι πληρωμής αποθηκεύτηκαν.');
            },
          ),
        ]),
      ),
      Panel(
        title: '🧩 Εμφάνιση και σειρά σελίδων',
        child: Builder(builder: (context) {
          final list = app.orderedPages.where((p) => p.key != 'settings').toList();
          final bar = app.shownPages.where((p) => p.key != 'settings').take(4).map((p) => p.key).toSet();
          final phone = MediaQuery.sizeOf(context).width < 760;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                'Σύρετε από το ☰ για να αλλάξετε τη σειρά${phone ? ' (οι 4 πρώτες μπαίνουν στην κάτω μπάρα)' : ''}. '
                'Με τον διακόπτη κρύβετε όσες δεν χρειάζεστε (π.χ. Χωράφι). Τα στοιχεία τους διατηρούνται.',
                style: TextStyle(color: c.ink3)),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorder: (from, to) => app.movePage(from, to > from ? to - 1 : to),
                children: [
                  for (final (i, p) in list.indexed)
                    Material(
                      key: ValueKey(p.key),
                      color: Colors.transparent,
                      child: Row(children: [
                        ReorderableDragStartListener(
                          index: i,
                          child: Padding(padding: const EdgeInsets.all(10), child: Icon(Icons.drag_handle_rounded, color: c.ink3)),
                        ),
                        Icon(p.icon, size: 22, color: app.pageOn(p.key) ? c.ink2 : c.ink3),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text.rich(TextSpan(children: [
                            TextSpan(text: p.label, style: TextStyle(fontWeight: FontWeight.w600, color: app.pageOn(p.key) ? null : c.ink3)),
                            if (phone && bar.contains(p.key)) TextSpan(text: '  · κάτω μπάρα', style: TextStyle(fontSize: 12.5, color: c.brand)),
                          ])),
                        ),
                        if (AppState.optionalPages.contains(p.key))
                          Switch(value: app.pageOn(p.key), onChanged: (v) => app.setPageOn(p.key, v))
                        else
                          const SizedBox(width: 60),
                      ]),
                    ),
                ],
              ),
            ),
            if (app.db!.settings['pageOrder'] != null)
              TextButton(onPressed: app.resetPageOrder, child: const Text('↺ Αρχική σειρά')),
          ]);
        }),
      ),
      if (Platform.isAndroid || Platform.isIOS)
        Panel(
          title: '🔔 Ειδοποιήσεις',
          child: NoticePanelBody(app: app),
        ),
      Panel(
        title: '🔒 PIN στο άνοιγμα',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (pinCfg != null) ...[
            const Text('Το NIKOnomy ζητάει PIN κάθε φορά που ανοίγει.'),
            const SizedBox(height: 12),
            Text('Αυτόματο κλείδωμα μετά από αδράνεια:', style: TextStyle(fontWeight: FontWeight.w700, color: c.ink2)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (m, l) in [(5, '5 λεπτά'), (15, '15 λεπτά'), (30, '30 λεπτά'), (60, '1 ώρα'), (0, 'Ποτέ')]) chip(l, lockMin == m, () => app.setLockMin(m)),
            ]),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton(onPressed: app.lockNow, child: const GText('🔒 Κλείδωμα τώρα')),
              OutlinedButton(onPressed: () => _pinDialog(context), child: const Text('Αλλαγή PIN')),
              OutlinedButton(onPressed: () => _pinOff(context), style: OutlinedButton.styleFrom(foregroundColor: c.exp), child: const Text('Αφαίρεση PIN')),
            ]),
          ] else ...[
            Text('Αν οριστεί, το NIKOnomy θα ζητάει έναν 4ψήφιο αριθμό κάθε φορά που ανοίγει, ώστε να μην τα ανοίγει όποιος πιάσει τη συσκευή. Κλειδώνει την εφαρμογή, όχι τα αρχεία: ${isDesktop ? 'σε κοινό υπολογιστή, όποιος χρησιμοποιεί τον ίδιο λογαριασμό μπορεί να ανοίξει τον φάκελο' : 'όποιος πάρει ένα αντίγραφο που αποθηκεύσατε μπορεί να το διαβάσει'}.', style: TextStyle(color: c.ink3)),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => _pinDialog(context), child: const GText('🔒 Ορισμός PIN')),
          ],
        ]),
      ),
    ];
  }

  Future<void> _pinDialog(BuildContext context) async {
    final has = app.pinCfg != null;
    final old = TextEditingController(), p1 = TextEditingController(), p2 = TextEditingController();
    String? err;
    var busy = false;
    final ok = await showDialog<bool>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        Future<void> save() async {
          set(() { busy = true; err = null; });
          String? e;
          if (has && !(await pin.checkPin(app.pinCfg, old.text.trim()))) {
            e = 'Το τρέχον PIN δεν είναι σωστό.';
          } else if (!RegExp(r'^\d{4}$').hasMatch(p1.text.trim())) {
            e = 'Το PIN πρέπει να είναι 4 αριθμοί.';
          } else if (p1.text.trim() != p2.text.trim()) {
            e = 'Τα δύο PIN δεν ταιριάζουν.';
          } else if (pin.easyPins.contains(p1.text.trim())) {
            e = 'Αυτό το PIN είναι πολύ εύκολο. Διαλέξτε άλλο.';
          }
          if (e != null) { set(() { busy = false; err = e; }); return; }
          if (ctx.mounted) Navigator.pop(ctx, true);
        }
        InputDecoration dec(String l) => InputDecoration(labelText: l, counterText: '');
        TextField f(TextEditingController ctl, String l, {bool focus = false}) =>
            TextField(controller: ctl, autofocus: focus, obscureText: true, maxLength: 4, keyboardType: TextInputType.number, decoration: dec(l), style: const TextStyle(fontSize: 22, letterSpacing: 8));
        return AlertDialog(
          title: GText(has ? '🔒 Αλλαγή PIN' : '🔒 Νέο PIN'),
          content: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (has) ...[f(old, 'Το τρέχον PIN', focus: true), const SizedBox(height: 10)],
              f(p1, 'Νέο PIN (4 αριθμοί)', focus: !has),
              const SizedBox(height: 10),
              f(p2, 'Επιβεβαίωση νέου PIN'),
              const SizedBox(height: 8),
              const Text('Διαλέξτε κάτι που θυμάστε, όχι 1234 ή 0000, και όχι το PIN της κάρτας ή του κινητού σας.'),
              if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: TextStyle(color: context.hf.exp, fontWeight: FontWeight.w700))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ακύρωση')),
            FilledButton(onPressed: busy ? null : save, child: Text(busy ? 'Έλεγχος…' : 'Αποθήκευση')),
          ],
        );
      }),
    );
    if (ok != true) return;
    final code = await app.setPin(p1.text.trim());
    if (!context.mounted) return;
    var wrote = false;
    await showDialog<void>(
      context: context, animationStyle: motionStyle(context),
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) => AlertDialog(
            title: const GText('🔒 Γράψτε αυτόν τον κωδικό σε χαρτί'),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Αν ξεχάσετε το PIN, με αυτόν τον κωδικό ξεκλειδώνει το NIKOnomy. Γράψτε τον και φυλάξτε τον σε ασφαλές σημείο.'),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: context.hf.brandSoft, borderRadius: BorderRadius.circular(20)),
                child: SelectableText('${code.substring(0, 4)} ${code.substring(4)}', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: 5, color: context.hf.brand)),
              ),
              CheckboxListTile(value: wrote, onChanged: (v) => set(() => wrote = v ?? false), title: const Text('Τον έγραψα σε χαρτί'), controlAffinity: ListTileControlAffinity.leading),
            ]),
            actions: [FilledButton(onPressed: wrote ? () => Navigator.pop(ctx) : null, child: const Text('Συνέχεια'))],
          )),
    );
    app.toast('Το PIN ορίστηκε. Θα ζητείται κάθε φορά που ανοίγει το NIKOnomy.');
  }

  Future<void> _pinOff(BuildContext context) async {
    final ctl = TextEditingController();
    String? err;
    await showDialog<void>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        Future<void> ok() async {
          if (!(await pin.checkPin(app.pinCfg, ctl.text.trim()))) { set(() => err = 'Λάθος PIN.'); return; }
          app.removePin();
          if (ctx.mounted) Navigator.pop(ctx);
        }
        return AlertDialog(
          title: const GText('🔒 Αφαίρεση PIN'),
          content: TextField(controller: ctl, autofocus: true, obscureText: true, maxLength: 4, keyboardType: TextInputType.number, onSubmitted: (_) => ok(),
              decoration: InputDecoration(labelText: 'Για να αφαιρεθεί το PIN, γράψτε το τρέχον PIN', errorText: err, counterText: '')),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Ακύρωση')), FilledButton(onPressed: ok, child: const Text('Αφαίρεση'))],
        );
      }),
    );
  }

  // ---------- Τα δεδομένα μου ----------
  List<Widget> _data(BuildContext context) {
    final c = context.hf;
    final st = app.storage;
    final backups = st.listBackups(), resets = st.listResets();
    final b = app.backup;
    final s = app.db!.settings;
    final prevM = months[int.parse(addMonths(curYM(), -1).substring(5)) - 1].replaceFirst(RegExp(r'ς$'), '');
    final closed = strOf(s['closedMonth']);
    return [
      Panel(
        title: '📅 Κλείσιμο μήνα',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          BoldText('Την 1η κάθε μήνα (ή την πρώτη φορά που θα ανοίξει μετά) η εφαρμογή παρουσιάζει τα αποτελέσματα του μήνα που έκλεισε και <b>αποθηκεύει αυτόματα τη σύνοψή του σε PDF</b>${isDesktop ? ', στον φάκελο «Μηνιαίες συνόψεις» δίπλα στα δεδομένα και στα αντίγραφα (cloud / USB)' : ''}.'),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Switch(
                value: s['monthClose'] != false,
                onChanged: (v) {
                  s['monthClose'] = v;
                  app.changed();
                  app.toast(v ? 'Το κλείσιμο μήνα είναι ενεργό.' : 'Το κλείσιμο μήνα απενεργοποιήθηκε.');
                },
              ),
              const SizedBox(width: 10),
              const Text('Αυτόματο κλείσιμο', style: TextStyle(fontSize: 16)),
            ]),
          ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            smallBtn(context, '📄 Κλείσιμο του $prevM τώρα', () async {
              if (!await runMonthClose(context, app, force: true)) app.toast('Δεν υπάρχουν κινήσεις ως τον $prevM.');
            }),
            if (isDesktop) smallBtn(context, '📂 Μηνιαίες συνόψεις', () => openDir(app.storage.monthsDir)),
          ]),
          if (closed.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text('Τελευταίος μήνας που έκλεισε: ${ymLabel(closed)}.', style: TextStyle(color: c.ink3))),
        ]),
      ),
      Panel(
        title: '📁 Θέση δεδομένων',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectableText(st.dataFile, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            isDesktop
                ? 'Τα δεδομένα αποθηκεύονται σε αυτόν τον φάκελο του υπολογιστή σας. '
                    'Κάθε μέρα κρατιέται αντίγραφο στον φάκελο «$backupDirName» (τα τελευταία $keepBackups).'
                : 'Τα δεδομένα είναι μόνο σε αυτή τη συσκευή. Κάθε μέρα κρατιέται αντίγραφο (τα τελευταία $keepBackups). '
                    'Για αντίγραφο σε άλλη θέση, πατήστε «Αποθήκευση αντιγράφου».',
            style: TextStyle(color: c.ink3),
          ),
          if (st.syncedBy case final cloud?) Padding(padding: const EdgeInsets.only(top: 8), child: Text(syncedText(cloud), style: TextStyle(color: c.ink2))),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (Platform.isWindows || Platform.isMacOS) OutlinedButton(onPressed: () => st.openFolder(st.dataDir), child: const GText('📂 Άνοιγμα φακέλου')),
            if (isDesktop) OutlinedButton(onPressed: () => _changeFolder(context), child: const Text('Αλλαγή φακέλου…')),
            OutlinedButton(onPressed: () => _export(context), child: const GText('💾 Αποθήκευση αντιγράφου…')),
            OutlinedButton(onPressed: () => _import(context), child: const GText('📂 Άνοιγμα αρχείου NIKOnomy…')),
            OutlinedButton(onPressed: () => exportTx(app, app.db!.transactions, 'Όλες οι κινήσεις', 'NIKOnomy-όλες-οι-κινήσεις.xlsx'), child: const GText('📊 Όλες οι κινήσεις για Excel')),
          ]),
          if (truthy(s['importNote'])) Padding(padding: const EdgeInsets.only(top: 10), child: Text('Εισαγωγή από ${truthy(s['importedFrom']) ? strOf(s['importedFrom']) : 'Excel'}. ${strOf(s['importNote'])}', style: TextStyle(color: c.ink3))),
        ]),
      ),
      if (isDesktop)
        Panel(
          title: '🛟 Δεύτερο αντίγραφο',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Τα αντίγραφα στον ίδιο υπολογιστή δεν βοηθούν αν χαλάσει ο δίσκος. Εδώ ορίζετε δεύτερη θέση, όπου το NIKOnomy κρατάει αυτόματα αντίγραφο σε κάθε αποθήκευση. '
                'Κρατιούνται τα αντίγραφα των τελευταίων $keepExtra ημερών.', style: TextStyle(color: c.ink3)),
            const SizedBox(height: 8),
            _extraRow(context, 'cloud', '☁️', 'Στο cloud (OneDrive ή Google Drive)',
                'Διαλέξτε έναν φάκελο μέσα στο OneDrive ή στο Google Drive. Από εκεί τα αντίγραφα ανεβαίνουν αυτόματα στο διαδίκτυο.', b?.cloud),
            _extraRow(context, 'usb', '🔌', 'Σε USB',
                'Βάλτε ένα USB στον υπολογιστή και διαλέξτε το. Όποτε είναι συνδεδεμένο, το NIKOnomy γράφει αντίγραφο.', b?.usb),
          ]),
        ),
      Panel(
        title: '🕘 Ημερήσια αντίγραφα',
        child: backups.isEmpty && resets.isEmpty
            ? const EmptyNote('Δεν υπάρχει ακόμα αντίγραφο. Δημιουργείται αυτόματα με την πρώτη αλλαγή της ημέρας.')
            : Column(children: [
                for (final r in resets)
                  RowItem(
                    icon: '🛟',
                    title: Text('Πριν το ξεκίνημα από την αρχή: ${r.label}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    sub: '${(r.file.lengthSync() / 1024).round()} KB',
                    actions: [smallBtn(context, 'Επαναφορά', () => _restore(context, r.file, r.label))],
                  ),
                for (final f in backups.take(10))
                  RowItem(
                    icon: '📄',
                    title: Text(shortDate(p.basename(f.path).substring(9, 19)), style: const TextStyle(fontWeight: FontWeight.w700)),
                    sub: '${(f.lengthSync() / 1024).round()} KB',
                    actions: [smallBtn(context, 'Επαναφορά', () => _restore(context, f, shortDate(p.basename(f.path).substring(9, 19))))],
                  ),
                if (backups.length > 10) Padding(padding: const EdgeInsets.only(top: 6), child: Text('και ${backups.length - 10} παλιότερα', style: TextStyle(color: c.ink3))),
              ]),
      ),
      Panel(
        title: '🧹 Ξεκίνημα από την αρχή',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Αδειάζει όλα τα στοιχεία από αυτή τη συσκευή και ξαναρχίζετε σαν την πρώτη φορά. Πρώτα κρατιέται αντίγραφο, για να μπορείτε να τα ξαναφέρετε.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: () => _reset(context), style: OutlinedButton.styleFrom(foregroundColor: c.exp), child: const Text('Εκκαθάριση δεδομένων…')),
        ]),
      ),
    ];
  }

  Widget _extraRow(BuildContext context, String kind, String icon, String title, String help, ExtraBackup? st) {
    final c = context.hf;
    final fresh = st?.last != null && DateTime.now().difference(DateTime.parse(st!.last!)).inDays < (kind == 'usb' ? 30 : 3);
    return RowItem(
      icon: icon,
      title: GText(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      sub: st == null
          ? help
          : '${st.dir}\nΤελευταίο αντίγραφο: ${agoText(st.last)}${!st.present ? (kind == 'usb' ? ' · το USB δεν είναι συνδεδεμένο' : ' · ο φάκελος δεν βρέθηκε') : ''}',
      subColor: st == null ? null : (fresh && st.present ? c.inc : c.exp),
      actions: st == null
          ? [smallBtn(context, kind == 'usb' ? 'Διαλέξτε το USB' : 'Διαλέξτε φάκελο', () => _chooseExtra(context, kind), primary: true)]
          : [
              smallBtn(context, '🛟 Αντίγραφο τώρα', () => app.run(Act('', 'bk-now', {'k': kind})), primary: true),
              if (Platform.isWindows || Platform.isMacOS) smallBtn(context, '📂 Άνοιγμα', () => app.storage.openFolder(p.join(st.dir, extraDirName))),
              smallBtn(context, 'Αλλαγή', () => _chooseExtra(context, kind)),
              smallBtn(context, 'Αφαίρεση', () => _removeExtra(context, kind)),
            ],
    );
  }

  Future<void> _chooseExtra(BuildContext context, String kind) async {
    // ignore: deprecated_member_use
    final dir = await FilePicker.getDirectoryPath(dialogTitle: kind == 'usb' ? 'Διαλέξτε το USB' : 'Διαλέξτε φάκελο στο OneDrive ή στο Google Drive');
    if (dir == null) return;
    app.storage.setBackupDir(kind, dir);
    app.run(Act('', 'bk-now', {'k': kind}));
  }

  Future<void> _removeExtra(BuildContext context, String kind) async {
    if (!await _confirm(context, 'Να διακοπούν τα αντίγραφα σε αυτή τη θέση;', '(Όσα έχουν γραφτεί δεν διαγράφονται.)')) return;
    app.storage.removeBackup(kind);
    app.backup = app.storage.backupStatus();
    app.changed();
  }

  Future<void> _changeFolder(BuildContext context) async {
    // ignore: deprecated_member_use
    final dir = await FilePicker.getDirectoryPath(dialogTitle: 'Επιλέξτε φάκελο για τα δεδομένα του NIKOnomy');
    if (dir == null || !context.mounted) return;
    var useExisting = false;
    if (app.storage.hasFileIn(dir)) {
      final r = await showDialog<int>(
        context: context, animationStyle: motionStyle(context),
        builder: (ctx) => AlertDialog(
          title: const Text('Στον φάκελο υπάρχει ήδη αρχείο NIKOnomy.'),
          content: const Text('Επιλέξτε ενέργεια:'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, 2), child: const Text('Ακύρωση')),
            OutlinedButton(onPressed: () => Navigator.pop(ctx, 1), child: const Text('Αντικατάσταση με τα τρέχοντα δεδομένα')),
            FilledButton(onPressed: () => Navigator.pop(ctx, 0), child: const Text('Χρήση του υπάρχοντος αρχείου')),
          ],
        ),
      );
      if (r == null || r == 2) return;
      useExisting = r == 0;
    }
    app.storage.changeFolder(dir, useExisting: useExisting);
    app.reloadFromDisk(other: useExisting);
    app.toast('Τα δεδομένα είναι τώρα στο $dir');
  }

  Future<void> _export(BuildContext context) async {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(app.db!.data)));
    try {
      final uri = await FilePicker.saveFile(fileName: 'NIKOnomy-αντίγραφο-${todayStr()}.json', bytes: bytes, mimeType: 'application/json', dialogTitle: 'Αποθήκευση αντιγράφου');
      if (uri != null) app.toast('Το αντίγραφο αποθηκεύτηκε ✓');
    } catch (e) {
      app.toast('Δεν αποθηκεύτηκε: $e');
    }
  }

  Future<void> _import(BuildContext context) async {
    final f = await FilePicker.pickFile(dialogTitle: 'Επιλέξτε αρχείο NIKOnomy', type: FileType.custom, allowedExtensions: ['json']);
    if (f == null || !context.mounted) return;
    final bytes = await f.readAsBytes();
    if (!context.mounted) return;
    if (!await _confirm(context, 'Να αντικαταστήσει ΟΛΑ τα τρέχοντα δεδομένα;', 'Το αρχείο «${f.name}» θα αντιγραφεί εδώ. Το ίδιο το αρχείο δεν αλλάζει. Τα τρέχοντα δεδομένα μένουν στα αντίγραφα ασφαλείας.')) return;
    final err = await app.importBytes(bytes, f.name);
    if (err != null) app.toast(err);
  }

  Future<void> _restore(BuildContext context, File f, String label) async {
    if (!await _confirm(context, 'Επαναφορά από το αντίγραφο της $label;', 'Τα τρέχοντα δεδομένα μένουν σε αντίγραφο με όνομα «HomeFlow-πριν-την-επαναφορά».')) return;
    final err = await app.restoreFrom(f);
    if (err != null) app.toast(err);
  }

  Future<void> _reset(BuildContext context) async {
    final c = context.hf, n = app.db!.transactions.length, hasPin = app.pinCfg != null;
    final ctl = TextEditingController();
    var sure = false, busy = false;
    String? err;
    final go = await showDialog<bool>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        Future<void> ok() async {
          if (busy) return;
          set(() { busy = true; err = null; });
          if (hasPin && !await pin.checkPin(app.pinCfg, ctl.text.trim())) {
            if (ctx.mounted) set(() { busy = false; err = 'Λάθος PIN.'; });
            return;
          }
          if (ctx.mounted) Navigator.pop(ctx, true);
        }
        Widget line(String s) => Padding(padding: const EdgeInsets.only(bottom: 10), child: BoldText(s));
        return AlertDialog(
          title: const GText('🧹 Να αδειάσουν όλα;'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                line('<b>Αδειάζουν:</b> ${n == 1 ? 'η 1 κίνηση' : 'οι $n κινήσεις'}, οι κατηγορίες, όλες οι ενότητες${hasPin ? ', οι ρυθμίσεις και το PIN' : ' και οι ρυθμίσεις'}.'),
                line('<b>Μένουν:</b> αντίγραφο με όσα έχετε τώρα, τα παλιότερα αντίγραφα, τα συνημμένα και οι μηνιαίες συνόψεις. Αν αλλάξετε γνώμη, τα ξαναφέρνετε από την πρώτη οθόνη ή από τις Ρυθμίσεις.'),
                if (app.sync?.on ?? false)
                  line('<b>Η οικογένεια δεν επηρεάζεται.</b> Αδειάζει μόνο αυτή η συσκευή και σταματάει εδώ ο συγχρονισμός. Οι άλλες συσκευές συνεχίζουν κανονικά.'),
                if (hasPin) const SizedBox(height: 8),
                if (hasPin)
                  TextField(controller: ctl, autofocus: true, obscureText: true, maxLength: 4, keyboardType: TextInputType.number, onSubmitted: (_) => ok(),
                      decoration: InputDecoration(labelText: 'Γράψτε το PIN σας', errorText: err, counterText: ''))
                else
                  CheckboxListTile(
                    value: sure, onChanged: (v) => set(() => sure = v ?? false), contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading, title: const Text('Ναι, θέλω να ξεκινήσω από την αρχή'),
                  ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ακύρωση')),
            FilledButton(onPressed: busy || !(hasPin || sure) ? null : ok, style: FilledButton.styleFrom(backgroundColor: c.exp), child: const Text('Εκκαθάριση')),
          ],
        );
      }),
    );
    if (go != true) return;
    app.toast(await app.resetAll() ?? 'Όλα άδειασαν. Κρατήθηκε αντίγραφο με όσα είχατε.');
  }

  // ---------- Έκδοση ----------
  List<Widget> _version(BuildContext context) => [
        Panel(title: '🔄 Έκδοση', child: VersionPanelBody(app: app)),
        if (feedbackEnabled)
          Panel(title: '✉️ Σχόλια', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Κάτι δεν δουλεύει ή σας μπερδεύει; Γράψτε μας. Δεν στέλνεται τίποτα από τα στοιχεία σας.'),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => openFeedback(context), child: const Text('Στείλτε μας σχόλια')),
          ])),
      ];
}

Future<bool> _confirm(BuildContext context, String title, String body) async =>
    await showDialog<bool>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ακύρωση')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ναι'))],
      ),
    ) ??
    false;
