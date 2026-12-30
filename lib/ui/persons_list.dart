// NIKOnomy · Πρόσωπα χωρίς λογαριασμό: ένα όνομα τη φορά, με «Προσθήκη» και ✕
import 'package:flutter/material.dart';

import '../app/state.dart';
import '../data/tx.dart';
import 'theme.dart';
import 'widgets.dart';

/// Η καρτέλα «Μέλη» όσο δεν υπάρχει ομάδα: μόνο ονόματα
class PersonsPanel extends StatelessWidget {
  const PersonsPanel({super.key, required this.app});
  final AppState app;
  @override
  Widget build(BuildContext context) => Panel(
        title: '👥 Ονόματα στις κινήσεις',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Οι επιλογές στο «Ποιος» κάθε κίνησης.', style: TextStyle(color: context.hf.ink3)),
          const SizedBox(height: 12),
          PersonsList(app: app),
        ]),
      );
}

class PersonsList extends StatefulWidget {
  const PersonsList({super.key, required this.app, this.canEdit = true});
  final AppState app;
  final bool canEdit;
  @override
  State<PersonsList> createState() => _PersonsListState();
}

class _PersonsListState extends State<PersonsList> {
  AppState get app => widget.app;
  final name = TextEditingController();

  @override
  void dispose() { name.dispose(); super.dispose(); }

  void _add() {
    final n = name.text.trim();
    if (n.isEmpty) return;
    if (app.persons.any((p) => normS(p) == normS(n))) { app.toast('Το όνομα «$n» υπάρχει ήδη.'); return; }
    name.clear();
    app.savePersons([...app.savedPersons, n]);
  }

  void _remove(String p) {
    final was = app.savedPersons;
    app.savePersons([for (final x in was) if (x != p) x]);
    app.toast('Το όνομα «$p» βγήκε από τις επιλογές. Όσες κινήσεις το έχουν μένουν όπως είναι.', undo: () => app.savePersons(was));
  }

  @override
  Widget build(BuildContext context) {
    final members = app.memberPersons.values.toSet();
    final list = [for (final p in app.savedPersons) if (!members.contains(p)) p];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final p in list) Chip(label: Text(p), deleteButtonTooltipMessage: 'Αφαίρεση: $p', onDeleted: widget.canEdit ? () => _remove(p) : null),
      ]),
      if (widget.canEdit) Padding(
        padding: EdgeInsets.only(top: list.isEmpty ? 0 : 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Row(children: [
            Expanded(child: TextField(controller: name, maxLength: 40, decoration: const InputDecoration(labelText: 'Νέο όνομα', counterText: ''), onSubmitted: (_) => _add())),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: _add, child: const Text('Προσθήκη')),
          ]),
        ),
      ),
    ]);
  }
}
