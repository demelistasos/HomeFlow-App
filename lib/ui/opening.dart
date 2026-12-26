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
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3300))
    ..addStatusListener((s) {
      if (s.isCompleted) setState(() => _done = true);
    });

  /// Από εδώ αρχίζει το πέρασμα στην εφαρμογή
  static const _exit = .58;
  late final _enter = _part(0, .11, Curves.easeOut);
  late final _name = _part(.22, .42, Curves.easeOutCubic);
  // πρώτα σβήνει το λογότυπο, λίγο μετά ανοίγει το φόντο και η εφαρμογή έρχεται απαλά στη θέση της
  late final _logoOut = _part(_exit, .76, Curves.easeInOut);
  late final _leave = _part(.70, 1, Curves.easeInOutSine);
  late final _arrive = _part(.70, 1, Curves.easeOutCubic);
  late final _parts = [_enter, _name, _logoOut, _leave, _arrive];
  CurvedAnimation _part(double a, double b, Curve curve) => CurvedAnimation(parent: _c, curve: Interval(a, b, curve: curve));

  bool _started = false, _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _done = true;
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    for (final p in _parts) {
      p.dispose();
    }
    _c.dispose();
    super.dispose();
  }

  void _skip() {
    if (_c.value < _exit) _c.forward(from: _exit);
  }

  @override
  Widget build(BuildContext context) {
    // η εφαρμογή μένει πάντα στην ίδια θέση του δέντρου, για να μη χαθεί η κατάστασή της όταν τελειώσει το άνοιγμα
    return Stack(fit: StackFit.expand, children: [
      ScaleTransition(scale: Tween(begin: .965, end: 1.0).animate(_arrive), child: widget.child),
      if (!_done)
        FadeTransition(
          opacity: ReverseAnimation(_leave),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _skip,
            child: Material(
              color: context.hf.bg,
              child: Center(
                child: FadeTransition(
                  opacity: ReverseAnimation(_logoOut),
                  child: ScaleTransition(
                    scale: Tween(begin: 1.0, end: 1.08).animate(_logoOut),
                    child: FadeTransition(
                      opacity: _enter,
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
            ),
          ),
        ),
    ]);
  }
}
