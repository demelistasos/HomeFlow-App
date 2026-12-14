// «Γκρι οθόνη» (σημείωση 14): στο κινητό, αλλαγή καρτελών και επιστροφή στην αρχική.
// Στις εκδόσεις release το Flutter δείχνει γκρι όταν «σκάσει» κάτι στη σχεδίαση· εδώ το λάθος φαίνεται.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/ui/widgets.dart';

void main() {
  setUpAll(() async {
    clock = () => DateTime(2026, 12, 12, 10);
    // η γραμματοσειρά της εφαρμογής (η προεπιλογή των δοκιμών έχει πολύ φαρδιά γράμματα)
    await (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load();
  });

  test('ονόματα (σημείωση 13): μία λέξη δεν σπάει, πολλές μοιράζονται ισόρροπα', () {
    double w(String x) => x.length * 10.0;
    expect(NameText.split('Παπαδόπουλος', 60, w), 'Παπαδόπουλος'); // μία λέξη: μένει (θα μικρύνει)
    expect(NameText.split('Γιώργος Παπαδόπουλος', 300, w), 'Γιώργος Παπαδόπουλος'); // χωράει
    expect(NameText.split('Γιώργος Παπαδόπουλος', 120, w), 'Γιώργος\nΠαπαδόπουλος');
    expect(NameText.split('Κατάστημα Ισογείου Οδού Ερμού', 200, w), 'Κατάστημα Ισογείου\nΟδού Ερμού');
  });

  const homeTabs = ['spent', 'remind', 'rent', 'planned', 'cal', 'recent'];

  for (final size in const [Size(400, 860), Size(360, 740)]) {
    for (final scale in const [1.0, 1.15, 1.3]) {
      testWidgets('κινητό ${size.width.toInt()} · γράμματα $scale: όλες οι καρτέλες και πίσω στην αρχική', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final dir = Directory.systemTemp.createTempSync('hf-grey-');
        addTearDown(() => dir.deleteSync(recursive: true));
        final app = AppState(Storage.at(dir.path));
        await tester.runAsync(() async {
          await app.init(timers: false);
          await app.replaceData(jsonDecode(File('test/parity/fixture.json').readAsStringSync()) as Map<String, dynamic>, 'δοκιμή');
        });
        app.db!.settings['fontScale'] = scale;
        await tester.pumpWidget(HomeFlowApp(app: app));
        await tester.pump(const Duration(seconds: 4));

        final errors = <String>[];
        Future<void> step(String what) async {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          final e = tester.takeException();
          if (e != null) errors.add('$what: $e');
        }

        for (var round = 0; round < 2; round++) {
          for (final t in homeTabs) {
            app.setTab('home', t);
            await step('αρχική/$t');
          }
          for (final p in pages) {
            app.go(p.key);
            await step(p.key);
            app.go('home');
            await step('πίσω στην αρχική από ${p.key}');
          }
          for (final t in homeTabs) {
            app.setTab('home', t);
            app.go('rent');
            await step('ενοίκια (αρχική/$t)');
            app.go('home');
            await step('αρχική/$t μετά από ενοίκια');
          }
        }
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    }
  }
}
