// Σειρά σελίδων (Ρυθμίσεις → σύρσιμο) και κάτω μπάρα στο κινητό
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/main.dart';

void main() {
  setUpAll(() async {
    clock = () => DateTime(2026, 12, 12, 10);
    await (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load();
  });

  testWidgets('σύρσιμο αλλάζει τη σειρά και την κάτω μπάρα· κρυμμένη σελίδα φεύγει', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('hf-order-');
    addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
    final app = AppState(Storage.at(dir.path));
    await tester.runAsync(() async {
      await app.init(timers: false);
      await app.replaceData(jsonDecode(File('test/parity/fixture.json').readAsStringSync()) as Map<String, dynamic>, 'δοκιμή');
    });
    await tester.pumpWidget(HomeFlowApp(app: app));
    await tester.pump(const Duration(seconds: 4));

    List<String> barLabels() => tester.widgetList<NavigationDestination>(find.byType(NavigationDestination)).map((d) => d.label).toList();
    expect(barLabels(), ['Αρχική', 'Κινήσεις', 'Ενοίκια', 'Λογαριασμοί', 'Περισσότερα']);

    app.go('settings');
    app.setTab('settings', 'general');
    await tester.pump(const Duration(milliseconds: 500));
    final title = find.text('\uFFFC Εμφάνιση και σειρά σελίδων');
    await tester.scrollUntilVisible(find.text('Χωράφι'), 200, scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(title, findsOneWidget);

    // Χωράφι: σύρσιμο προς τα πάνω (από τη λαβή του)
    final row = find.ancestor(of: find.text('Χωράφι'), matching: find.byType(Row)).first;
    final handle = find.descendant(of: row, matching: find.byIcon(Icons.drag_handle_rounded));
    final g = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 25; i++) { await g.moveBy(const Offset(0, -10)); await tester.pump(const Duration(milliseconds: 16)); }
    await g.up();
    for (var i = 0; i < 20; i++) { await tester.pump(const Duration(milliseconds: 100)); }
    final order = app.orderedPages.map((p) => p.key).toList();
    expect(order.indexOf('field'), lessThan(4), reason: '$order');
    expect(order.last, 'settings');
    expect(barLabels(), contains('Χωράφι'));

    // κρύψιμο: φεύγει από την μπάρα, μπαίνει η επόμενη
    app.setPageOn('field', false);
    await tester.pump(const Duration(milliseconds: 300));
    expect(barLabels(), isNot(contains('Χωράφι')));
    expect(barLabels().length, 5);
    app.resetPageOrder();
    app.setPageOn('field', true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(barLabels(), ['Αρχική', 'Κινήσεις', 'Ενοίκια', 'Λογαριασμοί', 'Περισσότερα']);
    expect(tester.takeException(), isNull);
  });
}
