import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

/// Το άνοιγμα της εφαρμογής: το Ν σχεδιάζεται, από κάτω εμφανίζεται το όνομα και μετά φαίνεται η εφαρμογή.
/// Παίζει μία φορά σε κάθε άνοιγμα. Ένα πάτημα το προσπερνάει. Με «Λιγότερη κίνηση» δεν εμφανίζεται καθόλου.
class Opening extends StatefulWidget {
  const Opening({super.key, required this.child});
  final Widget child;

  static const image = AssetImage('assets/opening.webp');

  @override
  State<Opening> createState() => _OpeningState();
}

class _OpeningState extends State<Opening> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2300))
    ..addStatusListener((s) {
      if (s.isCompleted) setState(() => _done = true);
    });
  late final _name = CurvedAnimation(parent: _c, curve: const Interval(.30, .52, curve: Curves.easeOutCubic));
  late final _leave = CurvedAnimation(parent: _c, curve: const Interval(.88, 1, curve: Curves.easeOut));
  bool _started = false, _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _done = true;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _leave.dispose();
    _c.dispose();
    super.dispose();
  }

  void _skip() {
    if (_c.value < .88) _c.forward(from: .88);
  }

  @override
  Widget build(BuildContext context) {
    // η εφαρμογή μένει πάντα στην ίδια θέση του δέντρου, για να μη χαθεί η κατάστασή της όταν τελειώσει το άνοιγμα
    return Stack(fit: StackFit.expand, children: [
      widget.child,
      if (!_done)
        FadeTransition(
          opacity: ReverseAnimation(_leave),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _skip,
            child: Material(
              color: context.hf.bg,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(40),
                      child: const Image(image: Opening.image, width: 170, height: 170, excludeFromSemantics: true),
                    ),
                    const SizedBox(height: 22),
                    FadeTransition(
                      opacity: _name,
                      child: SlideTransition(
                        position: Tween(begin: const Offset(0, .35), end: Offset.zero).animate(_name),
                        child: const Wordmark(size: 34),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}
