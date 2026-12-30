import 'package:intl/intl.dart';

class AppearanceRuntime {
  static const dateFormats = <String>[
    '', 'MM/dd/yy', 'dd/MM/yy', 'yyyy-MM-dd', 'dd MMM yyyy', 'MMM dd, yyyy',
  ];

  static String formatDate(DateTime date, String pattern, String locale) {
    if (pattern.isEmpty) return DateFormat.yMMMd(locale).format(date);
    return DateFormat(pattern, locale).format(date);
  }

  static String formatRelativeDate(DateTime date, DateTime now, String locale) {
    final target = DateTime(date.year, date.month, date.day);
    final today = DateTime(now.year, now.month, now.day);
    final difference = today.difference(target).inDays;
    if (difference == 0) return locale == 'hi' ? 'आज' : locale == 'te' ? 'ఈరోజు' : 'Today';
    if (difference == 1) return locale == 'hi' ? 'कल' : locale == 'te' ? 'నిన్న' : 'Yesterday';
    if (difference > 1 && difference < 7) {
      if (locale == 'hi') return '$difference दिन पहले';
      if (locale == 'te') return '$difference రోజుల క్రితం';
      return '$difference days ago';
    }
    return formatDate(date, '', locale);
  }
}
