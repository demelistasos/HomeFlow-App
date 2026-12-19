// HomeFlow · Χρώματα και γράμματα (από το 8-glass.css και 1-theme.css του παλιού HomeFlow)
import 'package:flutter/material.dart';

@immutable
class Hf extends ThemeExtension<Hf> {
  const Hf({
    required this.bg, required this.paper, required this.paper2, required this.ink, required this.ink2, required this.ink3,
    required this.line, required this.line2, required this.btn, required this.brand, required this.brandSoft,
    required this.inc, required this.incSoft, required this.exp, required this.expSoft, required this.warn, required this.warnSoft,
    required this.soft, required this.track, required this.blobs, required this.dark, this.solid = false,
  });
  final Color bg, paper, paper2, ink, ink2, ink3, line, line2, btn, brand, brandSoft, inc, incSoft, exp, expSoft, warn, warnSoft, soft, track;
  final List<Color> blobs;
  final bool dark;
  /// «Λιγότερη διαφάνεια»: κάρτες και κουμπιά συμπαγή, χωρίς θόλωμα
  final bool solid;

  static const light = Hf(
    bg: Color(0xFFE9ECFA), paper: Color(0xC7FFFFFF), paper2: Color(0x9EFFFFFF), ink: Color(0xFF12142B), ink2: Color(0xFF3F4460), ink3: Color(0xFF5C6180),
    line: Color(0x1F3C3C78), line2: Color(0x333C3C78), btn: Color(0xB3FFFFFF), brand: Color(0xFF4F46E5), brandSoft: Color(0x21635BFF),
    inc: Color(0xFF0E8A5F), incSoft: Color(0x2610B981), exp: Color(0xFFD12F4E), expSoft: Color(0x21F43F5E), warn: Color(0xFF8F5E00), warnSoft: Color(0x29F59E0B),
    soft: Color(0x80FFFFFF), track: Color(0x1A3C3C78),
    blobs: [Color(0xFFC4CCFF), Color(0xFFFFC9E6), Color(0xFFA9F1D6), Color(0xFFB9E3FF)], dark: false,
  );
  static const darkTheme = Hf(
    bg: Color(0xFF0A0B1A), paper: Color(0x80262A4E), paper2: Color(0x6B343862), ink: Color(0xFFF3F4FB), ink2: Color(0xFFC3C6DC), ink3: Color(0xFF9A9EBB),
    line: Color(0x1AFFFFFF), line2: Color(0x2EFFFFFF), btn: Color(0x17FFFFFF), brand: Color(0xFFA5A0FF), brandSoft: Color(0x338B85FF),
    inc: Color(0xFF4FD592), incSoft: Color(0x2934D399), exp: Color(0xFFFF8B75), expSoft: Color(0x2BFB7185), warn: Color(0xFFFFCB66), warnSoft: Color(0x26FBBF24),
    soft: Color(0x12FFFFFF), track: Color(0x1AFFFFFF),
    blobs: [Color(0xFF2B2A8F), Color(0xFF7A1F6B), Color(0xFF0B5B52), Color(0xFF123D7A)], dark: true,
  );

  /// Ίδια χρώματα, αλλά οι διάφανες επιφάνειες γίνονται συμπαγείς (όπως φαίνονται πάνω στο φόντο)
  Hf solidify() {
    Color s(Color x) => Color.alphaBlend(x, bg);
    return Hf(
      bg: bg, paper: s(paper), paper2: s(paper2), ink: ink, ink2: ink2, ink3: ink3, line: line, line2: line2, btn: s(btn), brand: brand, brandSoft: brandSoft,
      inc: inc, incSoft: incSoft, exp: exp, expSoft: expSoft, warn: warn, warnSoft: warnSoft, soft: s(soft), track: track, blobs: blobs, dark: dark, solid: true,
    );
  }

  @override
  Hf copyWith() => this;
  @override
  Hf lerp(Hf? other, double t) => t < .5 ? this : (other ?? this);
}

/// Επιλεγμένη καρτέλα ή επιλογή: σκούρο γυαλί (στη σκούρα εμφάνιση λευκό)
BoxDecoration selectedDecoration(Hf c) => BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: c.dark ? const [Color(0xFFFFFFFF), Color(0xFFE4E6F5)] : const [Color(0xFF2B2E55), Color(0xFF12142B)]),
      boxShadow: const [BoxShadow(color: Color(0x4012142B), offset: Offset(0, 3), blurRadius: 8, spreadRadius: -2)],
    );
Color selectedInk(Hf c) => c.dark ? const Color(0xFF12142B) : Colors.white;

/// Γυαλάδα πάνω στα γεμάτα κουμπιά (φως από πάνω, σκιά κάτω)
Widget _btnGloss(BuildContext context, Set<WidgetState> states, Widget? child) => DecoratedBox(
      decoration: const ShapeDecoration(shape: StadiumBorder(), gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x40FFFFFF), Color(0x00FFFFFF), Color(0x26000000)])),
      child: child,
    );
Widget _btnLight(BuildContext context, Set<WidgetState> states, Widget? child) => DecoratedBox(
      decoration: const ShapeDecoration(shape: StadiumBorder(), gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x66FFFFFF), Color(0x00FFFFFF)], stops: [0, .6])),
      child: child,
    );

extension HfX on BuildContext {
  Hf get hf => Theme.of(this).extension<Hf>()!;
}

ThemeData buildTheme(Hf c, {bool still = false}) {
  final scheme = ColorScheme.fromSeed(seedColor: c.brand, brightness: c.dark ? Brightness.dark : Brightness.light).copyWith(
    primary: c.brand, surface: c.dark ? const Color(0xFF171A33) : const Color(0xFFF6F7FE), onSurface: c.ink, error: c.exp,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'Commissioner', scaffoldBackgroundColor: Colors.transparent);
  return base.copyWith(
    extensions: [c],
    // «Λιγότερη κίνηση»: οι σελίδες αλλάζουν χωρίς κίνηση και τα κουμπιά χωρίς κύμα
    pageTransitionsTheme: still ? PageTransitionsTheme(builders: <TargetPlatform, PageTransitionsBuilder>{for (final p in TargetPlatform.values) p: const _NoTransition()}) : null,
    splashFactory: still ? NoSplash.splashFactory : null,
    textTheme: base.textTheme.apply(bodyColor: c.ink, displayColor: c.ink),
    snackBarTheme: SnackBarThemeData(backgroundColor: c.dark ? const Color(0xFF262A4E) : c.ink, contentTextStyle: const TextStyle(fontFamily: 'Commissioner', fontSize: 15, color: Colors.white)),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12), textStyle: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'Commissioner'), elevation: 2, shadowColor: const Color(0x5928286E), backgroundBuilder: _btnGloss)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(shape: const StadiumBorder(), foregroundColor: c.ink, side: BorderSide(color: c.line2), backgroundColor: c.btn, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), textStyle: const TextStyle(fontWeight: FontWeight.w600, fontFamily: 'Commissioner'), elevation: 1, shadowColor: const Color(0x3328286E), backgroundBuilder: c.dark ? null : _btnLight)),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: c.brand, textStyle: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'Commissioner'))),
    dialogTheme: DialogThemeData(backgroundColor: c.dark ? const Color(0xFF171A33) : const Color(0xFFF6F7FE), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: c.dark ? (c.solid ? Color.alphaBlend(const Color(0x22FFFFFF), c.bg) : const Color(0x22FFFFFF)) : Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c.line2, width: 2)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c.line2, width: 2)),
    ),
  );
}

class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> a, Animation<double> b, Widget child) => child;
}
