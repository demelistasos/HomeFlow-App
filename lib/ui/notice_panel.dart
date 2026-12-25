// HomeFlow · Ρυθμίσεις → «Ειδοποιήσεις» (κινητό): διακόπτης και μία ή περισσότερες ώρες
import 'dart:io';

import 'package:flutter/material.dart';

import '../app/state.dart';
import '../data/notify_plan.dart';
import 'theme.dart';

class NoticePanelBody extends StatelessWidget {
  const NoticePanelBody({super.key, required this.app});
  final AppState app;

  Future<void> _pick(BuildContext context, [String? old]) async {
    final db = app.db!;
    final from = old ?? '20:00';
    final t = await showTimePicker(
      context: context,
      helpText: old == null ? 'Νέα ώρα ειδοποίησης' : 'Αλλαγή ώρας',
      initialTime: TimeOfDay(hour: int.parse(from.substring(0, 2)), minute: int.parse(from.substring(3))),
      builder: (ctx, child) => MediaQuery(data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (t == null) return;
    final s = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (s == old) return;
    if (db.noticeTimes.contains(s)) { app.toast('Υπάρχει ήδη ειδοποίηση στις $s.'); return; }
    db.noticeTimes = [...db.noticeTimes.where((x) => x != old), s];
    app.changed();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    final on = db.settings['notify'] != false;
    final times = db.noticeTimes;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Switch(value: on, onChanged: (v) { db.settings['notify'] = v; app.changed(); }),
        const SizedBox(width: 10),
        const Expanded(child: Text('Ειδοποίηση για ό,τι πληρώνεται σήμερα και σε 2 μέρες (δόσεις, ενοίκια, ασφάλειες, ΚΤΕΟ, υπενθυμίσεις).')),
      ]),
      if (on) ...[
        const SizedBox(height: 12),
        Text('Ώρες', style: TextStyle(fontWeight: FontWeight.w700, color: c.ink2)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (final t in times)
            InputChip(
              label: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              tooltip: 'Αλλαγή ώρας',
              onPressed: () => _pick(context, t),
              deleteButtonTooltipMessage: 'Αφαίρεση',
              // η τελευταία ώρα δεν αφαιρείται: για καθόλου ειδοποιήσεις υπάρχει ο διακόπτης
              onDeleted: times.length == 1 ? null : () { db.noticeTimes = times.where((x) => x != t).toList(); app.changed(); },
            ),
          if (times.length < maxNoticeTimes) OutlinedButton(onPressed: () => _pick(context), child: const Text('+ Νέα ώρα')),
        ]),
        const SizedBox(height: 8),
        Text('Πατήστε μια ώρα για να την αλλάξετε. Ό,τι έχει ήδη πληρωθεί δεν ξαναεμφανίζεται.${Platform.isAndroid ? ' Το Android μπορεί να καθυστερήσει την ειδοποίηση λίγα λεπτά.' : ' Ανοίγετε το HomeFlow πού και πού, για να προγραμματίζονται και οι επόμενες.'}', style: TextStyle(color: c.ink3, fontSize: 13.5)),
      ],
    ]);
  }
}
