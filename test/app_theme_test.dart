import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aniyomi_legacy/core/theme/app_theme.dart';

void main() {
  test('both Material 3 theme variants are available', () {
    expect(AppTheme.light.useMaterial3, isTrue);
    expect(AppTheme.light.brightness, Brightness.light);
    expect(AppTheme.dark.useMaterial3, isTrue);
    expect(AppTheme.dark.brightness, Brightness.dark);
  });
}
