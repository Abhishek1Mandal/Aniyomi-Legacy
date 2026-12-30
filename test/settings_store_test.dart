import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aniyomi_legacy/features/settings/settings_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('settings values persist and are exposed through state', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = SettingsStore(prefs);
    await store.setValue('reader.keep_screen_on', false);
    await store.setValue('library.update_interval', '48');
    expect(store.state['reader.keep_screen_on'], isFalse);
    expect(store.state['library.update_interval'], '48');
    store.dispose();
  });

  test('multi-select preferences persist as string lists', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = SettingsStore(prefs);
    await store.setValue('library.update_restriction', <String>['wifi', 'charging']);
    expect(store.state['library.update_restriction'], ['wifi', 'charging']);
    store.dispose();
  });
}
