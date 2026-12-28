// HomeFlow – έσοδα και έξοδα του σπιτιού (Flutter)
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app/cloud.dart';
import 'app/errors.dart';
import 'app/state.dart';
import 'app/sync.dart';
import 'app/updater.dart';
import 'data/storage.dart';
import 'ui/forms.dart';
import 'ui/opening.dart';
import 'ui/pages/start_screens.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

Future<void> main(List<String> args) async {
  // Ολοκλήρωση ενημέρωσης: χωρίς παράθυρο, κάνει την αλλαγή της έκδοσης και κλείνει
  final i = args.indexOf(finishArg);
  if (i >= 0 && i + 1 < args.length) {
    await finishUpdate(args[i + 1]);
    exit(0);
  }
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('el');
  final storage = await Storage.open();
  installErrorLog(storage.configDir);
  final app = AppState(storage);
  if (cloudEnabled) app.cloud = Cloud(storage);
  await app.init();
  if (app.cloud case final cloud?) (app.sync = Sync(app, cloud)).start();
  runApp(HomeFlowApp(app: app, opening: true));
}

class HomeFlowApp extends StatefulWidget {
  const HomeFlowApp({super.key, required this.app, this.opening = false});
  final AppState app;

  /// Η κίνηση με το λογότυπο στο ξεκίνημα
  final bool opening;
  @override
  State<HomeFlowApp> createState() => _HomeFlowAppState();
}

class _HomeFlowAppState extends State<HomeFlowApp> with WidgetsBindingObserver {
  AppState get app => widget.app;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    app.hooks ??= AppHooks(app);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // πριν κλείσει ή πάει στο παρασκήνιο: να γραφτούν τα δεύτερα αντίγραφα που περιμένουν
    if (s == AppLifecycleState.detached || s == AppLifecycleState.paused) app.storage.flushExtra();
    if (s == AppLifecycleState.paused || s == AppLifecycleState.resumed) app.sync?.run();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final pref = app.themePref;
        final still = app.reduceMotion || MediaQuery.maybeDisableAnimationsOf(context) == true;
        final mode = pref == 'dark' ? ThemeMode.dark : pref == 'auto' ? ThemeMode.system : ThemeMode.light;
        return MaterialApp(
          title: 'NIKOnomy',
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: app.messenger,
          navigatorKey: app.navKey,
          theme: buildTheme(app.solidLook ? Hf.light.solidify() : Hf.light, still: still),
          darkTheme: buildTheme(app.solidLook ? Hf.darkTheme.solidify() : Hf.darkTheme, still: still),
          themeMode: mode,
          themeAnimationDuration: still ? Duration.zero : kThemeAnimationDuration,
          locale: const Locale('el'),
          supportedLocales: const [Locale('el'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            // μέγεθος γραμμάτων: η επιλογή του χρήστη × λίγη προσαρμογή στο μέγεθος του παραθύρου (όπως το παλιό)
            final fit = app.autoFit && mq.size.width >= 900 ? (0.5 * mq.size.width / 1440 + 0.5 * mq.size.height / 900).clamp(0.85, 1.3) : 1.0;
            final scale = app.fontScale / 1.15 * fit;
            return Listener(
              onPointerDown: (_) => app.activity(),
              onPointerSignal: (_) => app.activity(),
              child: MediaQuery(
                data: mq.copyWith(textScaler: TextScaler.linear(scale * mq.textScaler.scale(1)), disableAnimations: mq.disableAnimations || app.reduceMotion),
                child: GlassBackground(child: widget.opening ? Opening(child: child!) : child!),
              ),
            );
          },
          home: !app.ready
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : app.db == null
                  ? WelcomeScreen(app: app)
                  : app.locked
                      ? LockScreen(app: app)
                      : Shell(app: app),
        );
      },
    );
  }
}
