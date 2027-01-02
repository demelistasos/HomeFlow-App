// HomeFlow · Βοήθεια «Πώς κάνω…;» (F1, ή από την αναζήτηση)
import 'package:flutter/material.dart';

import '../data/help.dart';
import '../core/keys.dart';
import 'feedback.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> openHelp(BuildContext context, [int? topic, List<String> hiddenPages = const []]) => showDialog<void>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => _HelpDialog(topic: topic, hiddenPages: hiddenPages),
    );

class _HelpDialog extends StatefulWidget {
  const _HelpDialog({this.topic, required this.hiddenPages});
  final int? topic;
  final List<String> hiddenPages;
  @override
  State<_HelpDialog> createState() => _HelpDialogState();
}

class _HelpDialogState extends State<_HelpDialog> {
  late int? topic = widget.topic;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final t = topic == null ? null : helpTopics[topic!];
    return AlertDialog(
      title: Row(children: [
        Expanded(child: GText(t == null ? '❓ Βοήθεια' : '${t.$1} ${t.$2}')),
        IconButton(tooltip: 'Κλείσιμο', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
      ]),
      content: SizedBox(
        width: 620,
        child: t == null
            ? ListView(shrinkWrap: true, children: [
                for (var i = 0; i < helpTopics.length; i++)
                  if (helpShown(i, widget.hiddenPages))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Material(
                      color: c.paper2,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => topic = i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(children: [
                            SizedBox(width: 34, child: Text(helpTopics[i].$1, style: const TextStyle(fontSize: 20))),
                            Expanded(child: Text(helpTopics[i].$2, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ])
            : SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (var i = 0; i < t.$3.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(
                          width: 28, height: 28, alignment: Alignment.center, margin: const EdgeInsets.only(right: 12),
                          decoration: BoxDecoration(color: c.brandSoft, shape: BoxShape.circle),
                          child: Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w800, color: c.brand)),
                        ),
                        Expanded(child: Padding(padding: const EdgeInsets.only(top: 3), child: Text(keyText(t.$3[i]), style: const TextStyle(fontSize: 16, height: 1.35)))),
                      ]),
                    ),
                  const SizedBox(height: 6),
                  OutlinedButton(onPressed: () => setState(() => topic = null), child: const GText('◀ Όλες οι ερωτήσεις')),
                ]),
              ),
      ),
      actions: [
        if (feedbackEnabled) TextButton(onPressed: () => openFeedback(context), child: const GText('✉️ Στείλτε μας σχόλια')),
      ],
    );
  }
}
