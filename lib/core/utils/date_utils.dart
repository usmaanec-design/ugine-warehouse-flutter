import 'package:intl/intl.dart';

class AppDateUtils {
  AppDateUtils._();

  static final DateFormat _isoDate = DateFormat('yyyy-MM-dd');

  static String format(DateTime dt) => _isoDate.format(dt);

  static String today() => format(DateTime.now());

  static String yesterday() =>
      format(DateTime.now().subtract(const Duration(days: 1)));

  static String daysAgo(int days) =>
      format(DateTime.now().subtract(Duration(days: days)));

  static String startOfThisMonth() {
    final now = DateTime.now();
    return format(DateTime(now.year, now.month, 1));
  }

  static String startOfThisYear() {
    final now = DateTime.now();
    return format(DateTime(now.year, 1, 1));
  }

  static DateTime? tryParse(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    try {
      return DateTime.parse(value.trim());
    } catch (_) {
      return null;
    }
  }
}
