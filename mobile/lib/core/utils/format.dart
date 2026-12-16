import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

String shortHash(String h, {int head = 10, int tail = 6}) =>
    h.length <= head + tail ? h : '${h.substring(0, head)}…${h.substring(h.length - tail)}';

String grade(double? g) => g == null ? '–' : (g == g.roundToDouble() ? g.toStringAsFixed(0) : g.toStringAsFixed(1));

String niceDate(String iso, String lang) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return DateFormat.yMMMd(lang == 'en' ? 'en' : 'fr').format(d.toLocal());
}

Color hexColor(String hex) {
  final h = hex.replaceAll('#', '');
  return Color(int.parse(h.length == 6 ? 'FF$h' : h, radix: 16));
}

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}
