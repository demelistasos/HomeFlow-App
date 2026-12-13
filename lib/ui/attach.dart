// HomeFlow · Συνημμένα αρχεία (απόδειξη, μισθωτήριο, άδεια, ασφαλιστήριο…)
// Τα αρχεία αντιγράφονται στον φάκελο «Συνημμένα» δίπλα στα δεδομένα, όπως στο παλιό HomeFlow,
// και μπαίνουν και στα δεύτερα αντίγραφα (cloud / USB).
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app/state.dart';
import '../data/db.dart';
import '../data/phase5.dart';
import 'files.dart';
import 'theme.dart';

/// Διαλέγει αρχεία (ή στο κινητό φωτογραφία από την κάμερα) και τα αντιγράφει στον φάκελο «Συνημμένα».
Future<List<J>> pickAttachments(AppState app, {bool camera = false, String title = 'Επιλέξτε αρχείο για επισύναψη'}) async {
  final picked = <({String name, List<int> bytes})>[];
  try {
    if (camera) {
      final x = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 85, maxWidth: 2400);
      if (x == null) return [];
      picked.add((name: 'φωτογραφία-${DateTime.now().toIso8601String().substring(0, 19).replaceAll(':', '-')}.jpg', bytes: await x.readAsBytes()));
    } else {
      final files = await FilePicker.pickFiles(dialogTitle: title, type: FileType.custom, allowedExtensions: attExts);
      for (final f in files) {
        picked.add((name: f.name, bytes: await f.xFile.readAsBytes()));
      }
    }
  } catch (e) {
    app.toast('Δεν διαβάστηκε το αρχείο: $e');
    return [];
  }
  if (picked.isEmpty) return [];
  final r = app.storage.addAttachments(picked);
  if (r.error != null) app.toast(r.error!);
  return r.files;
}

Future<bool> _confirmRemove(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Να αφαιρεθεί αυτό το αρχείο;'),
        content: Text(Platform.isWindows ? 'Θα πάει στον Κάδο ανακύκλωσης.' : 'Θα σβηστεί από το κινητό.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Άκυρο')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Αφαίρεση')),
        ],
      ),
    ) ??
    false;

/// Τα συνημμένα ενός πράγματος (ενοικιαστής, αυτοκίνητο, ασφάλεια, κίνηση) με κουμπί «📎 Επισύναψη».
/// [list] είναι τα συνημμένα όπως είναι στα δεδομένα. [onChanged] καλείται με τη νέα λίστα.
class AttBlock extends StatelessWidget {
  const AttBlock({super.key, required this.app, required this.list, required this.onChanged, this.addLabel = '📎 Επισύναψη αρχείου', this.title});
  final AppState app;
  final List<dynamic> list;
  final void Function(List<J> next) onChanged;
  final String addLabel;
  final String? title;

  /// Για συνημμένα που είναι μέσα στα δεδομένα (ενοικιαστής, αυτοκίνητο, ασφάλεια): αλλάζει και αποθηκεύει
  factory AttBlock.of(AppState app, J owner, {Key? key}) => AttBlock(
        key: key,
        app: app,
        list: (owner['attachments'] as List?) ?? const [],
        onChanged: (next) {
          owner['attachments'] = next;
          app.changed();
        },
      );

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final items = listOf(list);
    Future<void> add({bool camera = false}) async {
      final files = await pickAttachments(app, camera: camera, title: title ?? 'Επιλέξτε αρχείο για επισύναψη');
      if (files.isEmpty) return;
      onChanged([...items, ...files]);
      app.toast(files.length == 1 ? 'Επισυνάφθηκε: ${files[0]['name']}' : 'Επισυνάφθηκαν ${files.length} αρχεία');
    }

    return Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      for (final a in items)
        Container(
          decoration: BoxDecoration(color: c.paper2, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line2)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () async {
                final err = await openFile(app.storage.attPath(strOf(a['file'])));
                if (err != null) app.toast(err == 'Το αρχείο δεν βρέθηκε.' ? 'Το αρχείο δεν βρέθηκε στον φάκελο «Συνημμένα».' : err);
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 7, 6, 7),
                child: Text('${attIcon(strOf(a['name']))} ${strOf(a['name'])}', style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
            IconButton(
              tooltip: 'Αφαίρεση',
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              onPressed: () async {
                if (!await _confirmRemove(context)) return;
                onChanged(items.where((x) => x['file'] != a['file']).toList());
                await app.storage.removeAttachment(strOf(a['file']));
              },
              icon: const Icon(Icons.close),
            ),
          ]),
        ),
      OutlinedButton(onPressed: add, child: Text(addLabel)),
      if (Platform.isAndroid) OutlinedButton(onPressed: () => add(camera: true), child: const Text('📷 Φωτογραφία')),
    ]);
  }
}
