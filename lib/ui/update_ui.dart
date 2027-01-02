// HomeFlow · «Υπάρχει νέα έκδοση»: η κίτρινη μπάρα στο πάνω μέρος και το κομμάτι «Έκδοση» στις Ρυθμίσεις
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/errors.dart';
import '../app/state.dart';
import '../app/updater.dart';
import 'files.dart';
import 'theme.dart';
import 'widgets.dart';

String updStatusText(AppState app) => switch (app.updStatus) {
      'checking' => 'Έλεγχος…',
      'noapk' => 'Η έκδοση ${app.noApk} βγήκε μόνο για υπολογιστή.',
      'latest' => 'Έχετε την τελευταία έκδοση ✓',
      'downloading' => 'Κατέβασμα της νέας έκδοσης…',
      'progress' => 'Κατέβασμα της νέας έκδοσης… ${app.updPct}%',
      'verifying' => 'Έλεγχος ότι κατέβηκε σωστά…',
      'installing' => 'Ετοιμάζεται η νέα έκδοση…',
      'restarting' => 'Το NIKOnomy κλείνει και ξανανοίγει με τη νέα έκδοση…',
      'error' => app.updError ?? 'Παρουσιάστηκε πρόβλημα.',
      _ => '',
    };

Future<void> _ask(BuildContext context, AppState app) async {
  final r = app.update;
  if (r == null) return;
  if (!Platform.isWindows || !r.canAutoWindows) {
    // στο κινητό: η νέα έκδοση κατεβαίνει από τη σελίδα της (APK)
    await launchUrl(Uri.parse(r.apkUrl ?? r.url), mode: LaunchMode.externalApplication);
    return;
  }
  final ok = await showDialog<bool>(
    context: context, animationStyle: motionStyle(context),
    builder: (ctx) => AlertDialog(
      title: Text('Ενημέρωση στην έκδοση ${r.version}'),
      content: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (r.changes.isNotEmpty) ...[
            const Text('Τι άλλαξε', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            changesList(ctx, r.changes, max: 10),
            const SizedBox(height: 14),
          ],
          const Text('Το NIKOnomy θα κατεβάσει τη νέα έκδοση, θα ελέγξει ότι κατέβηκε σωστά, θα κλείσει και θα ξανανοίξει μόνο του. '
              'Τα στοιχεία σας δεν αλλάζουν. Πριν από την ενημέρωση κρατιέται και αντίγραφο ασφαλείας.'),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Αργότερα')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const GText('⬇️ Ενημέρωση τώρα')),
      ],
    ),
  );
  if (ok == true) await app.installUpdate();
}

/// «Τι άλλαξε»: ως [max] γραμμές
Widget changesList(BuildContext context, List<String> l, {int max = 3}) {
  final st = TextStyle(fontSize: 13.5, color: context.hf.ink2);
  return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
    for (final x in l.take(max)) Text('• $x', maxLines: 2, overflow: TextOverflow.ellipsis, style: st),
    if (l.length > max) Text('και ${l.length - max} ακόμα', style: st),
  ]);
}

/// Η μπάρα στο πάνω μέρος όταν υπάρχει νέα έκδοση (ή όταν γίνεται η ενημέρωση)
class UpdateBar extends StatelessWidget {
  const UpdateBar({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final st = app.updStatus;
    final busy = const {'downloading', 'progress', 'verifying', 'installing', 'restarting'}.contains(st);
    final show = busy || (app.update != null && !app.updLater && (st == 'available' || st == 'error'));
    if (!show) return const SizedBox.shrink();
    return Material(
      color: c.warnSoft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: LayoutBuilder(builder: (context, bc) {
          final info = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const GText('🔄 ', style: TextStyle(fontSize: 18)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  busy || st == 'error' ? updStatusText(app) : 'Υπάρχει νέα έκδοση του NIKOnomy (${app.update!.version}).',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (!busy && st != 'error' && app.update!.changes.isNotEmpty) changesList(context, app.update!.changes),
              ]),
            ),
          ]);
          final buttons = <Widget>[
            if (busy && st == 'progress') SizedBox(width: 120, child: LinearProgressIndicator(value: app.updPct / 100)),
            if (!busy) ...[
              FilledButton(onPressed: () => _ask(context, app), child: GText(Platform.isWindows && app.update!.canAutoWindows ? '⬇️ Ενημέρωση τώρα' : '⬇️ Κατέβασμα')),
              const SizedBox(width: 8),
              TextButton(onPressed: () { app.updLater = true; app.refresh(); }, child: const Text('Αργότερα')),
            ],
          ];
          // στο κινητό τα κουμπιά μπαίνουν από κάτω, για να χωράει το «τι άλλαξε»
          return bc.maxWidth < 600
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [info, if (buttons.isNotEmpty) const SizedBox(height: 6), Row(children: buttons)])
              : Row(children: [Expanded(child: info), ...buttons]);
        }),
      ),
    );
  }
}

/// 5 γρήγορα πατήματα στον αριθμό έκδοσης ανοίγουν ή κλείνουν τα «Μέλη», όσο δοκιμάζεται.
class FamilySwitch extends StatefulWidget {
  const FamilySwitch({super.key, required this.app, required this.child});
  final AppState app;
  final Widget child;
  @override
  State<FamilySwitch> createState() => _FamilySwitchState();
}

class _FamilySwitchState extends State<FamilySwitch> {
  int _taps = 0;
  DateTime _last = DateTime(0);

  void _tap() {
    final t = DateTime.now();
    _taps = t.difference(_last) < const Duration(seconds: 1) ? _taps + 1 : 1;
    _last = t;
    if (_taps < 5) return;
    _taps = 0;
    widget.app.switchFamily();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(behavior: HitTestBehavior.opaque, onTap: _tap, child: widget.child);
}

/// Ρυθμίσεις → Έκδοση
class VersionPanelBody extends StatelessWidget {
  const VersionPanelBody({super.key, required this.app, this.from = channel});
  final AppState app;
  final String from;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FamilySwitch(app: app, child: Text('NIKOnomy έκδοση $appVersion', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18))),
      const SizedBox(height: 6),
      Text(
        from == 'play'
            ? 'Οι νέες εκδόσεις έρχονται από το Google Play. Τα στοιχεία σας δεν αλλάζουν.'
            : from == 'link'
            ? 'Όταν βγαίνει νέα έκδοση, σας στέλνουμε εμείς το νέο αρχείο. Εγκαταστήστε το χωρίς να σβήσετε την εφαρμογή: τα στοιχεία σας μένουν.'
            : Platform.isWindows
            ? 'Όταν βγαίνει νέα έκδοση, εμφανίζεται μπάρα στο πάνω μέρος. Η ενημέρωση γίνεται μόνο όταν πατήσετε «Ενημέρωση τώρα»: '
                'το NIKOnomy κατεβάζει τη νέα έκδοση, ελέγχει ότι κατέβηκε σωστά, κλείνει και ξανανοίγει μόνο του. Τα στοιχεία σας δεν αλλάζουν.'
            : Platform.isIOS || Platform.isMacOS
            ? 'Στις συσκευές Apple η νέα έκδοση δεν έρχεται ακόμα μόνη της: εγκαθίσταται από το Mac. Τα στοιχεία σας δεν αλλάζουν.'
            : 'Όταν βγαίνει νέα έκδοση, εμφανίζεται μπάρα στο πάνω μέρος με κουμπί «Κατέβασμα». Ανοίγει τη σελίδα της έκδοσης για να εγκαταστήσετε το νέο αρχείο. Τα στοιχεία σας δεν αλλάζουν.',
        style: TextStyle(color: c.ink3),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (from == '' && !Platform.isIOS && !Platform.isMacOS) OutlinedButton(
          onPressed: AppState.updatesEnabled ? () => app.checkUpdates(manual: true) : () => app.toast('Δοκιμαστική λειτουργία: δεν ελέγχεται.'),
          child: const Text('Έλεγχος για νέα έκδοση'),
        ),
        if (Platform.isWindows)
          OutlinedButton(
            onPressed: () async {
              final log = app.updLog;
              if (!File(log.file).existsSync()) log('έκδοση $appVersion: δεν έχει γίνει ακόμα καμία ενημέρωση');
              await openFile(log.file);
            },
            child: const GText('📝 Ημερολόγιο ενημερώσεων'),
          ),
        OutlinedButton(
          onPressed: () async {
            final f = File(errorLogFile(app.storage.configDir));
            if (!f.existsSync()) {
              app.toast('Δεν έχουν καταγραφεί σφάλματα ✓');
              return;
            }
            await openFile(f.path); // στο κινητό ανοίγει «Κοινοποίηση», για να το στείλετε
          },
          child: const GText('🐞 Ημερολόγιο σφαλμάτων'),
        ),
        if (Platform.isWindows)
          OutlinedButton(
            onPressed: () async {
              final n = await fixShortcuts(app.updLog);
              app.toast(n > 0 ? 'Οι συντομεύσεις ανανεώθηκαν ($n).' : 'Δεν βρέθηκαν συντομεύσεις για ανανέωση.');
            },
            child: const GText('🔧 Διόρθωση συντομεύσεων'),
          ),
        if (app.updStatus.isNotEmpty) Text(app.update != null && app.updStatus == 'available' ? 'Υπάρχει νέα έκδοση: ${app.update!.version}' : updStatusText(app), style: TextStyle(color: c.ink3)),
      ]),
    ]);
  }
}
