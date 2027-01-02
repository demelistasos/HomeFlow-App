// Νέο αρχείο: ο χρήστης διαλέγει ποιες ενότητες βλέπει. Οι υπόλοιπες κρύβονται χωρίς να χάνεται τίποτα.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/help.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/ui/search.dart';

void main() {
  setUpAll(() async {
    clock = () => DateTime(2026, 12, 12, 10);
    await (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load();
  });

  Future<AppState> open(WidgetTester t, {Size size = const Size(400, 860)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final dir = Directory.systemTemp.createTempSync('hf-sections-');
    addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
    final app = AppState(Storage.at(dir.path));
    await t.runAsync(() => app.init(timers: false));
    await t.pumpWidget(HomeFlowApp(app: app));
    await t.pump(const Duration(seconds: 1));
    return app;
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await t.pump(const Duration(milliseconds: 400));
  }

  Future<void> start(WidgetTester t, AppState app) async {
    await t.ensureVisible(find.text('Ξεκινάμε'));
    await t.pump();
    await t.runAsync(() async {
      await t.tap(find.text('Ξεκινάμε'));
      for (var i = 0; i < 100 && (app.db == null || app.saveState != SaveState.ok); i++) { await Future<void>.delayed(const Duration(milliseconds: 20)); }
    });
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
  }

  test('η πρώτη οθόνη έχει όλες τις σελίδες που κρύβονται', () {
    expect({for (final s in AppState.sections) s.$1}, AppState.optionalPages.toSet());
  });

  for (final size in const [Size(320, 640), Size(400, 860), Size(1440, 900)]) {
    testWidgets('νέο αρχείο ${size.width.toInt()}: μένουν μόνο όσα διάλεξε', (t) async {
      final app = await open(t, size: size);
      await tap(t, find.textContaining('Ξεκινάω από την αρχή', findRichText: true));
      expect(t.takeException(), isNull);
      expect(app.db, isNull, reason: 'τίποτα δεν γράφεται πριν επιλέξει');
      await tap(t, find.text('Αυτοκίνητα'));
      await tap(t, find.text('Ιστορικό'));
      await start(t, app);
      expect([for (final p in app.shownPages) p.key], ['home', 'list', 'money', 'recurring', 'cars', 'year', 'settings']);
      final saved = jsonDecode(File(app.storage.dataFile).readAsStringSync()) as Map;
      expect((saved['settings'] as Map)['hiddenPages'], ['rent', 'tax', 'people', 'field', 'history']);
      app.setPageOn('rent', true);
      expect(app.shownPages.any((p) => p.key == 'rent'), isTrue);
      await t.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('«Πίσω» γυρίζει στο καλωσόρισμα χωρίς αρχείο', (t) async {
    final app = await open(t);
    await tap(t, find.textContaining('Ξεκινάω από την αρχή', findRichText: true));
    await t.binding.handlePopRoute();
    await t.pump();
    expect(find.text('Ξεκινάμε'), findsNothing);
    expect(find.textContaining('Ξεκινάω από την αρχή', findRichText: true), findsOneWidget);
    expect(app.db, isNull);
  });

  testWidgets('υπάρχοντα στοιχεία: όλα φαίνονται όπως πριν, και η απόκρυψη δεν σβήνει τίποτα', (t) async {
    final app = await open(t);
    final text = File('test/parity/fixture.json').readAsStringSync();
    await t.runAsync(() => app.replaceData(jsonDecode(text) as Map<String, dynamic>, 'δοκιμή'));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Ξεκινάμε'), findsNothing);
    expect(app.shownPages.length, pages.length);

    final tenant = app.db!.tenants.first['name'] as String;
    String stuff() => jsonEncode({...app.db!.data}..remove('settings')..remove('savedAt'));
    final before = stuff();
    await t.runAsync(() async {
      for (final p in AppState.optionalPages) { app.setPageOn(p, false); }
      await app.persist();
    });
    expect(stuff(), before);
    expect(searchHits(app, tenant).any((h) => h.title == tenant), isTrue, reason: 'τα στοιχεία βρίσκονται πάντα');
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('αναζήτηση και βοήθεια: χωρίς τις κρυμμένες σελίδες, σωστά πλήκτρα', (t) async {
    final app = await open(t);
    await t.runAsync(() => app.startFresh(hidden: ['rent', 'field']));
    Iterable<String> titles(String q) => searchHits(app, q).map((h) => h.title);
    expect(titles(''), isNot(contains('Ενοίκια')));
    expect(titles('ποτισμα'), isNot(contains('Χωράφι')));
    expect(titles('ενοικιαστης').any((x) => x.contains('ενοικιαστής')), isFalse);
    expect(searchHits(app, 'Λογαριασμοί').firstWhere((h) => h.title == 'Λογαριασμοί').kbd, 'Ctrl+3');
    final rent = helpTopics.indexWhere((h) => h.$1 == '🔑');
    expect(helpShown(rent, app.hiddenPages), isFalse);
    expect(helpShown(rent, const []), isTrue);
    app.setPageOn('rent', true);
    expect(titles(''), contains('Ενοίκια'));
    await t.pump(const Duration(seconds: 5));
  });
}
