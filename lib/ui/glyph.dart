import 'package:flutter/material.dart';

/// Απλά εικονίδια στη θέση των emoji σε κουμπιά, καρτέλες και τίτλους.
/// Οι κατηγορίες κρατούν τα δικά τους emoji: δεν περνούν από εδώ.
const _glyphs = <String, IconData>{
  '📎': Icons.attach_file_rounded,
  '📂': Icons.folder_open_rounded,
  '📁': Icons.folder_rounded,
  '🔄': Icons.sync_rounded,
  '📷': Icons.photo_camera_rounded,
  '🗑': Icons.delete_outline_rounded,
  '📊': Icons.bar_chart_rounded,
  '📄': Icons.description_outlined,
  '💳': Icons.credit_card_rounded,
  '🏦': Icons.account_balance_wallet_rounded,
  '🏠': Icons.home_rounded,
  '📅': Icons.event_rounded,
  '📆': Icons.calendar_month_rounded,
  '🗓': Icons.calendar_month_rounded,
  '✏': Icons.edit_rounded,
  '✎': Icons.edit_rounded,
  '👤': Icons.person_rounded,
  '🪙': Icons.payments_rounded,
  '💵': Icons.payments_rounded,
  '⏳': Icons.hourglass_bottom_rounded,
  '🔁': Icons.repeat_rounded,
  '🔔': Icons.notifications_rounded,
  '🚗': Icons.directions_car_rounded,
  '🚪': Icons.logout_rounded,
  '⚙': Icons.settings_rounded,
  '⚡': Icons.bolt_rounded,
  '📍': Icons.speed_rounded,
  '🔧': Icons.build_rounded,
  '💧': Icons.water_drop_rounded,
  '💶': Icons.euro_rounded,
  '💰': Icons.savings_rounded,
  '🏧': Icons.local_atm_rounded,
  '📌': Icons.push_pin_rounded,
  '💱': Icons.currency_exchange_rounded,
  '🛡': Icons.shield_rounded,
  '✨': Icons.auto_awesome_rounded,
  '📈': Icons.trending_up_rounded,
  '📉': Icons.trending_down_rounded,
  '🔑': Icons.key_rounded,
  '⚠': Icons.warning_amber_rounded,
  '❓': Icons.help_outline_rounded,
  '❔': Icons.help_outline_rounded,
  '📒': Icons.menu_book_rounded,
  '💡': Icons.lightbulb_rounded,
  '🌱': Icons.grass_rounded,
  '📋': Icons.list_alt_rounded,
  '🕘': Icons.history_rounded,
  '🗄': Icons.inventory_2_rounded,
  '📦': Icons.inventory_2_rounded,
  '⏰': Icons.alarm_rounded,
  '🤝': Icons.handshake_rounded,
  '🧾': Icons.receipt_long_rounded,
  '🎨': Icons.palette_rounded,
  '💾': Icons.save_rounded,
  '☀': Icons.light_mode_rounded,
  '🌙': Icons.dark_mode_rounded,
  '🖥': Icons.computer_rounded,
  '👋': Icons.waving_hand_rounded,
  '👪': Icons.family_restroom_rounded,
  '🧩': Icons.dashboard_customize_rounded,
  '🔒': Icons.lock_rounded,
  '🛟': Icons.backup_rounded,
  '🧹': Icons.cleaning_services_rounded,
  '☁': Icons.cloud_rounded,
  '🔌': Icons.usb_rounded,
  '🧪': Icons.science_rounded,
  '⚖': Icons.balance_rounded,
  '⬇': Icons.download_rounded,
  '📝': Icons.notes_rounded,
  '🐞': Icons.bug_report_rounded,
  '➖': Icons.remove_rounded,
  '➕': Icons.add_rounded,
  '🏛': Icons.account_balance_rounded,
  '🔠': Icons.format_size_rounded,
  '🌍': Icons.public_rounded,
  '🖼': Icons.image_rounded,
  '🏁': Icons.flag_rounded,
  '🔍': Icons.search_rounded,
  '◀': Icons.chevron_left_rounded,
  '▶': Icons.play_arrow_rounded,
  '↩': Icons.undo_rounded,
};

final _lead = RegExp('^(\\+ )?(${_glyphs.keys.map(RegExp.escape).join('|')})\uFE0F?\\s*', unicode: true);

/// Το απλό εικονίδιο για ένα emoji, αν υπάρχει
IconData? glyphIcon(String emoji) => _glyphs[emoji.replaceAll('️', '').trim()];

/// Ένα emoji μόνο του (εκκρεμότητες, καρτέλες): εικονίδιο αν υπάρχει, αλλιώς το emoji
class Glyph extends StatelessWidget {
  const Glyph(this.emoji, {super.key, this.size = 20, this.color});
  final String emoji;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final ic = glyphIcon(emoji);
    if (ic == null) return Text(emoji, style: TextStyle(fontSize: size, color: color)); // το χρώμα πιάνει μόνο τα απλά σύμβολα (−, +)
    return Icon(ic, size: size + 2, color: color ?? DefaultTextStyle.of(context).style.color);
  }
}

/// Τα κομμάτια ενός κειμένου που ξεκινά με emoji: (πρόθεμα, εικονίδιο, υπόλοιπο)
(String, IconData, String)? _split(String s) {
  final m = _lead.firstMatch(s);
  if (m == null) return null;
  final ic = _glyphs[m.group(2)!];
  if (ic == null) return null;
  return (m.group(1) ?? '', ic, s.substring(m.end));
}

/// Κομμάτι κειμένου (TextSpan) με το αρχικό emoji ως εικονίδιο
InlineSpan gSpan(String text, {TextStyle? style}) {
  final p = _split(text);
  if (p == null) return TextSpan(text: text, style: style);
  return TextSpan(style: style, children: [
    if (p.$1.isNotEmpty) TextSpan(text: p.$1),
    _iconSpan(p.$2, style),
    TextSpan(text: ' ${p.$3}'),
  ]);
}

InlineSpan _iconSpan(IconData ic, TextStyle? style) => WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Builder(builder: (context) {
        final st = DefaultTextStyle.of(context).style.merge(style);
        final fs = st.fontSize ?? 14;
        return Icon(ic, size: fs * 1.2, color: st.color);
      }),
    );

/// Όπως το Text, αλλά το αρχικό emoji γίνεται απλό εικονίδιο
class GText extends StatelessWidget {
  const GText(this.text, {super.key, this.style, this.maxLines, this.overflow, this.textAlign, this.softWrap});
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final bool? softWrap;
  @override
  Widget build(BuildContext context) {
    final p = _split(text);
    if (p == null) return Text(text, style: style, maxLines: maxLines, overflow: overflow, textAlign: textAlign, softWrap: softWrap);
    return Text.rich(
      TextSpan(children: [
        if (p.$1.isNotEmpty) TextSpan(text: p.$1),
        _iconSpan(p.$2, style),
        TextSpan(text: ' ${p.$3}'),
      ]),
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      softWrap: softWrap,
      semanticsLabel: p.$1 + p.$3,
    );
  }
}
