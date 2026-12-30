// Στοίχιση στις φόρμες: δύο πεδία δίπλα δίπλα ξεκινούν στο ίδιο ύψος, και στο κινητό πιάνουν όλο το πλάτος.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/main.dart';

Future<void> _open(WidgetTester tester, Size size, String form, String id) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final dir = Directory.systemTemp.createTempSync('homeflow-align');
  addTearDown(() => dir.deleteSync(recursive: true));
  final app = AppState(Storage.at(dir.path));
  await tester.runAsync(() async {
    await app.init(timers: false);
    await app.replaceData(jsonDecode(File('test/parity/fixture.json').readAsStringSync()) as Map<String, dynamic>, 'δοκιμή');
  });
  await tester.pumpWidget(HomeFlowApp(app: app));
  await tester.pump(const Duration(seconds: 4));
  app.hooks!.openP3(form, {'id': id});
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 1));
}

/// Το κουτί του πεδίου που βρίσκεται κάτω από τον τίτλο
Rect _box(WidgetTester tester, String label) =>
    tester.getRect(find.descendant(of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first, matching: find.byType(TextField)).first);

void main() {
  // με τα κανονικά γράμματα, αλλιώς οι τίτλοι βγαίνουν πολύ πιο φαρδιοί και σπάνε σε δύο γραμμές
  setUpAll(() => (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load());

  const bank = 'Τράπεζα', name = 'Όνομα ή αριθμός λογαριασμού';

  testWidgets('στοιχεία λογαριασμού, υπολογιστής: ίδιο ύψος, ίσα πλάτη, ως την άκρη του «Δικαιούχος»', (tester) async {
    await _open(tester, const Size(1440, 900), 'acc-edit', 'a1');
    final b = _box(tester, bank), n = _box(tester, name);
    final owner = tester.getRect(find.widgetWithText(TextField, 'Πατέρας'));
    expect(tester.getTopLeft(find.text(bank)).dy, tester.getTopLeft(find.text(name)).dy);
    expect(n.top, b.top);
    expect(n.width, b.width);
    expect(b.left, owner.left);
    expect(n.right, owner.right);
    expect(tester.takeException(), isNull);
  });

  testWidgets('στοιχεία λογαριασμού, κινητό: το ένα κάτω από το άλλο, σε όλο το πλάτος', (tester) async {
    await _open(tester, const Size(400, 1400), 'acc-edit', 'a1');
    final b = _box(tester, bank), n = _box(tester, name);
    final owner = tester.getRect(find.widgetWithText(TextField, 'Πατέρας'));
    expect(n.top, greaterThan(b.bottom));
    expect((b.left, b.right), (owner.left, owner.right));
    expect((n.left, n.right), (owner.left, owner.right));
    expect(tester.takeException(), isNull);
  });

  testWidgets('σέρβις αυτοκινήτου: οι τίτλοι στο ίδιο ύψος', (tester) async {
    await _open(tester, const Size(1440, 900), 'car-service', 'c1');
    final y = tester.getTopLeft(find.text('Χιλιόμετρα στο σέρβις')).dy;
    expect(tester.getTopLeft(find.text('Επόμενο σέρβις στα (km)')).dy, y);
    expect(tester.getTopLeft(find.text('Ημερομηνία')).dy, y);
    expect(tester.takeException(), isNull);
  });
}
