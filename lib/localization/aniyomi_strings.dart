import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:xml/xml.dart';

/// Runtime string resources using Aniyomi's Moko-style layout:
/// assets/moko-resources/base/strings.xml and locale-specific folders.
/// English is the base resource; missing translated keys fall back to base.
class AniyomiStrings {
  AniyomiStrings(this.locale, this._strings);
  final Locale locale;
  final Map<String, String> _strings;

  static const supportedLocales = <Locale>[Locale('en'), Locale('hi'), Locale('te')];
  static const LocalizationsDelegate<AniyomiStrings> delegate = _AniyomiStringsDelegate();
  static AniyomiStrings? of(BuildContext context) => Localizations.of<AniyomiStrings>(context, AniyomiStrings);

  String _get(String key) => _strings[key] ?? key;
  String get appTitle => _get('app_title');
  String get anime => _get('anime');
  String get manga => _get('manga');
  String get updates => _get('updates');
  String get history => _get('history');
  String get browse => _get('browse');
  String get more => _get('more');
  String get settings => _get('settings');
  String get appearance => _get('appearance');
  String get theme => _get('theme');
  String get display => _get('display');
  String get themeMode => _get('theme_mode');
  String get followSystem => _get('follow_system');
  String get light => _get('light');
  String get dark => _get('dark');
  String get appTheme => _get('app_theme');
  String get pureBlack => _get('pure_black');
  String get pureBlackSummary => _get('pure_black_summary');
  String get language => _get('language');
  String get systemDefault => _get('system_default');
  String get english => _get('english');
  String get hindi => _get('hindi');
  String get telugu => _get('telugu');
  String get tabletMode => _get('tablet_mode');
  String get automatic => _get('automatic');
  String get always => _get('always');
  String get landscape => _get('landscape');
  String get never => _get('never');
  String get startScreen => _get('start_screen');
  String get animeStart => _get('anime_start');
  String get mangaStart => _get('manga_start');
  String get updatesStart => _get('updates_start');
  String get historyStart => _get('history_start');
  String get browseStart => _get('browse_start');
  String get startScreenSummary => _get('start_screen_summary');
  String get navigationStyle => _get('navigation_style');
  String get moveManga => _get('move_manga');
  String get moveUpdates => _get('move_updates');
  String get moveHistory => _get('move_history');
  String get moveBrowse => _get('move_browse');
  String get dateFormat => _get('date_format');
  String get relativeTime => _get('relative_time');
  String get relativeTimeSummary => _get('relative_time_summary');
  String get themePresets => _get('theme_presets');
  String get system => _get('system');
  String get today => _get('today');
  String get yesterday => _get('yesterday');
  String get noItems => _get('no_items');
  String get moreDescription => _get('more_description');
  String get settingsDescription => _get('settings_description');
  String get openSettings => _get('open_settings');
  String get startRequiresRestart => _get('start_requires_restart');
  String get readingExperience => _get('reading_experience');
  String get settingsIntro => _get('settings_intro');
  String get librarySubtitle => _get('library_subtitle');
  String get readerSubtitle => _get('reader_subtitle');
  String get homeTagline => _get('home_tagline');
  String get quickAccess => _get('quick_access');
  String get exploreSources => _get('explore_sources');
  String get browseCatalogue => _get('browse_catalogue');
  String get recentlyUpdated => _get('recently_updated');
  String get updatesEmpty => _get('updates_empty');
  String get discover => _get('discover');
  String get connectSource => _get('connect_source');
  String get libraryEmpty => _get('library_empty');
  String get extensionsTitle => _get('extensions_title');
  String get extensionsDescription => _get('extensions_description');
  String get runtimeStatus => _get('runtime_status');
  String get checking => _get('checking');
  String get checkBridge => _get('check_bridge');
  String get checkingBridge => _get('checking_bridge');
  String get addRepository => _get('add_repository');
  String get addRepositoryDetail => _get('add_repository_detail');
  String get installExtension => _get('install_extension');
  String get installExtensionDetail => _get('install_extension_detail');
  String get loadSource => _get('load_source');
  String get loadSourceDetail => _get('load_source_detail');
  String get callMethods => _get('call_methods');
  String get callMethodsDetail => _get('call_methods_detail');
  String get library => _get('library');
  String get reader => _get('reader');
}

class _AniyomiStringsDelegate extends LocalizationsDelegate<AniyomiStrings> {
  const _AniyomiStringsDelegate();
  @override
  bool isSupported(Locale locale) => ['en', 'hi', 'te'].contains(locale.languageCode);
  @override
  Future<AniyomiStrings> load(Locale locale) async {
    final code = isSupported(locale) ? locale.languageCode : 'en';
    final base = await _loadXml('assets/moko-resources/base/strings.xml');
    if (code != 'en') base.addAll(await _loadXml('assets/moko-resources/$code/strings.xml'));
    return SynchronousFuture(AniyomiStrings(Locale(code), base));
  }
  @override
  bool shouldReload(_AniyomiStringsDelegate old) => false;
}

Future<Map<String, String>> _loadXml(String asset) async {
  final source = await rootBundle.loadString(asset);
  final document = XmlDocument.parse(source);
  return {
    for (final node in document.rootElement.findElements('string'))
      if (node.getAttribute('name') != null) node.getAttribute('name')!: node.innerText,
  };
}
