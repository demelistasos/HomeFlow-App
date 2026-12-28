// HomeFlow · Ειδοποιήσεις στο κινητό (Android, iPhone, iPad) για πληρωμές, δόσεις και υπενθυμίσεις
// Κάθε φορά που ανοίγει η εφαρμογή ή αλλάζει κάτι, ξαναπρογραμματίζονται οι ειδοποιήσεις των επόμενων 45 ημερών.
import 'dart:async';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/format.dart' show parseDay;
import '../data/db.dart';
import '../data/notify_plan.dart';

class Notifier {
  Notifier._();
  static final instance = Notifier._();
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Timer? _debounce;

  static bool get supported => Platform.isAndroid || Platform.isIOS;

  /// Το iOS κρατάει ως 64 προγραμματισμένες ειδοποιήσεις· οι πιο κοντινές μπαίνουν πρώτες
  static const maxPending = 60;

  Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Europe/Athens'));
    }
    await _plugin.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher'), iOS: DarwinInitializationSettings()));
    await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    _ready = true;
  }

  /// Ξαναπρογραμματίζει τις ειδοποιήσεις (λίγο μετά την τελευταία αλλαγή)
  void schedule(Db db, {bool enabled = true}) {
    if (!supported) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), () => _schedule(db, enabled));
  }

  /// Άδειασαν τα δεδομένα: να μην έρθουν ειδοποιήσεις για όσα δεν υπάρχουν πια
  Future<void> clear() async {
    if (!supported) return;
    _debounce?.cancel();
    try { await _init(); await _plugin.cancelAll(); } catch (_) {/* θα ξαναπρογραμματιστούν με το νέο αρχείο */}
  }

  Future<void> _schedule(Db db, bool enabled) async {
    try {
      await _init();
      await _plugin.cancelAll();
      if (!enabled) return;
      const details = NotificationDetails(
        android: AndroidNotificationDetails('payments', 'Πληρωμές και υπενθυμίσεις',
            channelDescription: 'Τι πληρώνεται σήμερα και τις επόμενες μέρες', importance: Importance.defaultImportance, styleInformation: BigTextStyleInformation('')),
        iOS: DarwinNotificationDetails(),
      );
      final nowTz = tz.TZDateTime.now(tz.local);
      var id = 1;
      final times = db.noticeTimes;
      for (final n in db.notificationPlan()) {
        final d = parseDay(n.day);
        for (final t in times) {
          final at = tz.TZDateTime(tz.local, d.year, d.month, d.day, int.parse(t.substring(0, 2)), int.parse(t.substring(3)));
          if (Platform.isIOS && id > maxPending) return;
          if (at.isBefore(nowTz)) continue; // η ώρα πέρασε: έχει ήδη βγει (ή φαίνεται στις «Υπενθυμίσεις»)
          await _plugin.zonedSchedule(id: id++, scheduledDate: at, notificationDetails: details, androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, title: n.title, body: n.body);
        }
      }
    } catch (_) {/* οι ειδοποιήσεις δεν πρέπει ποτέ να εμποδίζουν την εφαρμογή */}
  }
}
