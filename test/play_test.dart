// Η έκδοση για το Google Play (--dart-define=PLAY=true): ενημερώνεται από το Play, όχι από το GitHub
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/ui/theme.dart';
import 'package:homeflow/ui/update_ui.dart';

void main() {
  for (final play in const [true, false]) {
    testWidgets('Ρυθμίσεις → Έκδοση, ${play ? 'από το Play' : 'εκτός Play'}', (tester) async {
      final dir = Directory.systemTemp.createTempSync('hf-play-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final app = AppState(Storage.at(dir.path));
      await tester.pumpWidget(MaterialApp(theme: buildTheme(Hf.light), home: Scaffold(body: VersionPanelBody(app: app, play: play))));
      expect(find.textContaining('έρχονται από το Google Play'), play ? findsOneWidget : findsNothing);
      expect(find.text('Έλεγχος για νέα έκδοση'), play ? findsNothing : findsOneWidget);
    });
  }
}
