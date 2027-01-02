// Ρυθμίσεις → Έκδοση, ανάλογα με το πώς δόθηκε η εφαρμογή (--dart-define=CHANNEL=…): μόνο οι εκδόσεις του GitHub έχουν κουμπί ελέγχου
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/ui/theme.dart';
import 'package:homeflow/ui/update_ui.dart';

// το κείμενο στο κενό αλλάζει ανά σύστημα (Windows, Mac, Android): εδώ μόνο ό,τι λένε όλα
void main() {
  for (final (from, text) in const [('play', 'έρχονται από το Google Play'), ('link', 'σας στέλνουμε εμείς το νέο αρχείο'), ('', 'Τα στοιχεία σας δεν αλλάζουν')]) {
    testWidgets('Ρυθμίσεις → Έκδοση, CHANNEL=$from', (tester) async {
      final dir = Directory.systemTemp.createTempSync('hf-channel-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final app = AppState(Storage.at(dir.path));
      await tester.pumpWidget(MaterialApp(theme: buildTheme(Hf.light), home: Scaffold(body: VersionPanelBody(app: app, from: from))));
      expect(find.textContaining(text), findsOneWidget);
      expect(find.text('Έλεγχος για νέα έκδοση'), from == '' && !Platform.isMacOS ? findsOneWidget : findsNothing);
    });
  }
}
