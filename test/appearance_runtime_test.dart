import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:aniyomi_legacy/features/settings/appearance_runtime.dart';

void main() {
  setUpAll(() => initializeDateFormatting());

  group('AppearanceRuntime', () {
    test('formats the supported explicit date patterns', () {
      final date = DateTime(2026, 12, 30);
      expect(AppearanceRuntime.formatDate(date, 'yyyy-MM-dd', 'en'), '2026-12-30');
      expect(AppearanceRuntime.formatDate(date, 'MM/dd/yy', 'en'), '12/30/26');
      expect(AppearanceRuntime.formatDate(date, 'dd/MM/yy', 'en'), '30/12/26');
    });

    test('formats relative today and yesterday labels', () {
      final now = DateTime(2026, 12, 30);
      expect(AppearanceRuntime.formatRelativeDate(now, now, 'en'), 'Today');
      expect(AppearanceRuntime.formatRelativeDate(now.subtract(const Duration(days: 1)), now, 'en'), 'Yesterday');
      expect(AppearanceRuntime.formatRelativeDate(now, now, 'hi'), 'आज');
      expect(AppearanceRuntime.formatRelativeDate(now, now, 'te'), 'ఈరోజు');
    });
  });
}
