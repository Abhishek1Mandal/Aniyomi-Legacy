import 'package:flutter_test/flutter_test.dart';
import 'package:aniyomi_legacy/core/config/app_config.dart';

void main() {
  test('app configuration exposes the product name', () {
    expect(AppConfig.appName, 'Aniyomi Legacy');
  });
}
