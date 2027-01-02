// HomeFlow · «Στείλτε μας σχόλια»: ανοίγει ένα έτοιμο email. Μέσα μπαίνουν μόνο η έκδοση και το σύστημα,
// ποτέ στοιχεία από το αρχείο. Τίποτα δεν στέλνεται μόνο του: το email το στέλνει ο χρήστης.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/updater.dart' show appVersion;
import 'theme.dart';
import 'widgets.dart';

/// Το email που δέχεται τα σχόλια. Αν είναι κενό, το κουμπί δεν φαίνεται πουθενά.
@visibleForTesting
String feedbackEmail = const String.fromEnvironment('FEEDBACK_EMAIL', defaultValue: 'stilvonapps@gmail.com');

bool get feedbackEnabled => feedbackEmail.isNotEmpty;

/// Π.χ. «Android 14 …». Μόνο το σύστημα, όχι όνομα υπολογιστή ή χρήστη.
String get _system {
  const names = {'windows': 'Windows', 'android': 'Android', 'macos': 'Mac', 'ios': 'iPhone/iPad', 'linux': 'Linux'};
  final v = Platform.operatingSystemVersion.replaceAll(RegExp(r'["\s]+'), ' ').trim();
  return '${names[Platform.operatingSystem] ?? Platform.operatingSystem} · ${v.length > 60 ? v.substring(0, 60) : v}';
}

/// Το έτοιμο email. Το Uri(queryParameters:) θα έβαζε «+» στα κενά, γι' αυτό η κωδικοποίηση γίνεται εδώ.
Uri feedbackUri({String? system}) {
  final body = [
    'Τι προσπαθούσατε να κάνετε;', '', '',
    'Τι έγινε, ή τι σας μπέρδεψε;', '', '',
    'Τι θα θέλατε να αλλάξει;', '', '',
    '----',
    'Έκδοση: $appVersion',
    'Σύστημα: ${system ?? _system}',
  ].join('\r\n');
  String enc(String s) => Uri.encodeComponent(s);
  return Uri.parse('mailto:$feedbackEmail?subject=${enc('Σχόλια για το NIKOnomy $appVersion')}&body=${enc(body)}');
}

Future<void> openFeedback(BuildContext context) => showDialog<void>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => const _FeedbackDialog(),
    );

class _FeedbackDialog extends StatefulWidget {
  const _FeedbackDialog();
  @override
  State<_FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<_FeedbackDialog> {
  String note = '';

  /// Το σύστημα απαντάει «άνοιξε» και όταν δεν υπάρχει εφαρμογή για email, γι' αυτό το παράθυρο μένει, με τη διεύθυνση.
  Future<void> _open() async {
    try { await launchUrl(feedbackUri(), mode: LaunchMode.externalApplication); } catch (_) {}
    if (mounted) setState(() => note = 'Δεν άνοιξε email; Αντιγράψτε τη διεύθυνση και γράψτε μας από όπου θέλετε.');
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: feedbackEmail));
    if (mounted) setState(() => note = 'Η διεύθυνση αντιγράφηκε.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return AlertDialog(
      title: const Text('Στείλτε μας σχόλια'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Θα ανοίξει ένα έτοιμο email. Θα το δείτε και θα το στείλετε εσείς.', style: TextStyle(fontSize: 16, height: 1.4)),
            const SizedBox(height: 10),
            const Text('Μέσα γράφει μόνο την έκδοση και το σύστημα της συσκευής σας. Μη γράψετε ποσά, και μη στείλετε φωτογραφία της οθόνης όπου φαίνονται ποσά ή ονόματα.', style: TextStyle(fontSize: 16, height: 1.4)),
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SelectableText(feedbackEmail, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              OutlinedButton(onPressed: _copy, child: const Text('Αντιγραφή')),
            ]),
            if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(note, style: TextStyle(color: c.ink2, fontWeight: FontWeight.w600))),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Κλείσιμο')),
        FilledButton(onPressed: _open, child: const Text('Άνοιγμα email')),
      ],
    );
  }
}
