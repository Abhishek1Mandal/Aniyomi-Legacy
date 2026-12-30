import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_hi.dart';
import 'app_localizations_te.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('hi'),
    Locale('te')
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Aniyomi Legacy'**
  String get appTitle;

  /// No description provided for @anime.
  ///
  /// In en, this message translates to:
  /// **'Anime'**
  String get anime;

  /// No description provided for @manga.
  ///
  /// In en, this message translates to:
  /// **'Manga'**
  String get manga;

  /// No description provided for @updates.
  ///
  /// In en, this message translates to:
  /// **'Updates'**
  String get updates;

  /// No description provided for @history.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get history;

  /// No description provided for @browse.
  ///
  /// In en, this message translates to:
  /// **'Browse'**
  String get browse;

  /// No description provided for @more.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @display.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get display;

  /// No description provided for @themeMode.
  ///
  /// In en, this message translates to:
  /// **'App theme mode'**
  String get themeMode;

  /// No description provided for @followSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow system'**
  String get followSystem;

  /// No description provided for @light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get light;

  /// No description provided for @dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get dark;

  /// No description provided for @appTheme.
  ///
  /// In en, this message translates to:
  /// **'App theme'**
  String get appTheme;

  /// No description provided for @pureBlack.
  ///
  /// In en, this message translates to:
  /// **'Pure black dark theme'**
  String get pureBlack;

  /// No description provided for @pureBlackSummary.
  ///
  /// In en, this message translates to:
  /// **'Use a true black background when dark theme is active.'**
  String get pureBlackSummary;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'App language'**
  String get language;

  /// No description provided for @systemDefault.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get systemDefault;

  /// No description provided for @english.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get english;

  /// No description provided for @hindi.
  ///
  /// In en, this message translates to:
  /// **'Hindi'**
  String get hindi;

  /// No description provided for @telugu.
  ///
  /// In en, this message translates to:
  /// **'Telugu'**
  String get telugu;

  /// No description provided for @tabletMode.
  ///
  /// In en, this message translates to:
  /// **'Tablet UI mode'**
  String get tabletMode;

  /// No description provided for @automatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get automatic;

  /// No description provided for @always.
  ///
  /// In en, this message translates to:
  /// **'Always use tablet layout'**
  String get always;

  /// No description provided for @landscape.
  ///
  /// In en, this message translates to:
  /// **'Landscape only'**
  String get landscape;

  /// No description provided for @never.
  ///
  /// In en, this message translates to:
  /// **'Never use tablet layout'**
  String get never;

  /// No description provided for @startScreen.
  ///
  /// In en, this message translates to:
  /// **'Start screen'**
  String get startScreen;

  /// No description provided for @animeStart.
  ///
  /// In en, this message translates to:
  /// **'Anime'**
  String get animeStart;

  /// No description provided for @mangaStart.
  ///
  /// In en, this message translates to:
  /// **'Manga'**
  String get mangaStart;

  /// No description provided for @updatesStart.
  ///
  /// In en, this message translates to:
  /// **'Updates'**
  String get updatesStart;

  /// No description provided for @historyStart.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get historyStart;

  /// No description provided for @browseStart.
  ///
  /// In en, this message translates to:
  /// **'Browse'**
  String get browseStart;

  /// No description provided for @startScreenSummary.
  ///
  /// In en, this message translates to:
  /// **'Applied the next time the app starts.'**
  String get startScreenSummary;

  /// No description provided for @navigationStyle.
  ///
  /// In en, this message translates to:
  /// **'Navigation style'**
  String get navigationStyle;

  /// No description provided for @moveManga.
  ///
  /// In en, this message translates to:
  /// **'Move Manga to More'**
  String get moveManga;

  /// No description provided for @moveUpdates.
  ///
  /// In en, this message translates to:
  /// **'Move Updates to More'**
  String get moveUpdates;

  /// No description provided for @moveHistory.
  ///
  /// In en, this message translates to:
  /// **'Move History to More'**
  String get moveHistory;

  /// No description provided for @moveBrowse.
  ///
  /// In en, this message translates to:
  /// **'Move Browse to More'**
  String get moveBrowse;

  /// No description provided for @dateFormat.
  ///
  /// In en, this message translates to:
  /// **'Date format'**
  String get dateFormat;

  /// No description provided for @relativeTime.
  ///
  /// In en, this message translates to:
  /// **'Relative time format'**
  String get relativeTime;

  /// No description provided for @relativeTimeSummary.
  ///
  /// In en, this message translates to:
  /// **'Show Today, Yesterday and other relative dates where a date is displayed.'**
  String get relativeTimeSummary;

  /// No description provided for @themePresets.
  ///
  /// In en, this message translates to:
  /// **'Theme presets'**
  String get themePresets;

  /// No description provided for @system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get system;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// No description provided for @noItems.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get noItems;

  /// No description provided for @moreDescription.
  ///
  /// In en, this message translates to:
  /// **'Additional destinations and application settings'**
  String get moreDescription;

  /// No description provided for @settingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Configure app appearance and behaviour'**
  String get settingsDescription;

  /// No description provided for @openSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get openSettings;

  /// No description provided for @startRequiresRestart.
  ///
  /// In en, this message translates to:
  /// **'Start screen preference is saved and will apply on next app launch.'**
  String get startRequiresRestart;

  /// No description provided for @readingExperience.
  ///
  /// In en, this message translates to:
  /// **'Reading experience'**
  String get readingExperience;

  /// No description provided for @settingsIntro.
  ///
  /// In en, this message translates to:
  /// **'Configure appearance and reading preferences.'**
  String get settingsIntro;

  /// No description provided for @librarySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Categories, updates and library behaviour'**
  String get librarySubtitle;

  /// No description provided for @readerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Reading modes, navigation and image rendering'**
  String get readerSubtitle;

  /// No description provided for @homeTagline.
  ///
  /// In en, this message translates to:
  /// **'Your anime & manga space'**
  String get homeTagline;

  /// No description provided for @quickAccess.
  ///
  /// In en, this message translates to:
  /// **'Quick access'**
  String get quickAccess;

  /// No description provided for @exploreSources.
  ///
  /// In en, this message translates to:
  /// **'Explore sources'**
  String get exploreSources;

  /// No description provided for @browseCatalogue.
  ///
  /// In en, this message translates to:
  /// **'Browse catalogue'**
  String get browseCatalogue;

  /// No description provided for @recentlyUpdated.
  ///
  /// In en, this message translates to:
  /// **'Recently updated'**
  String get recentlyUpdated;

  /// No description provided for @updatesEmpty.
  ///
  /// In en, this message translates to:
  /// **'Your updates will appear here after you add sources and library entries.'**
  String get updatesEmpty;

  /// No description provided for @discover.
  ///
  /// In en, this message translates to:
  /// **'Discover something\\nworth watching.'**
  String get discover;

  /// No description provided for @connectSource.
  ///
  /// In en, this message translates to:
  /// **'Connect an extension source to get started.'**
  String get connectSource;

  /// No description provided for @libraryEmpty.
  ///
  /// In en, this message translates to:
  /// **'Your manga and anime collection will live here.'**
  String get libraryEmpty;

  /// No description provided for @extensionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Original Aniyomi extensions'**
  String get extensionsTitle;

  /// No description provided for @extensionsDescription.
  ///
  /// In en, this message translates to:
  /// **'The selected compatibility strategy is to reuse the original Android extension ABI. APK discovery, signature validation, class loading and source invocation must be ported into the native Android host.'**
  String get extensionsDescription;

  /// No description provided for @runtimeStatus.
  ///
  /// In en, this message translates to:
  /// **'Native runtime status'**
  String get runtimeStatus;

  /// No description provided for @checking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get checking;

  /// No description provided for @checkBridge.
  ///
  /// In en, this message translates to:
  /// **'Check compatibility bridge'**
  String get checkBridge;

  /// No description provided for @checkingBridge.
  ///
  /// In en, this message translates to:
  /// **'Checking native compatibility bridge…'**
  String get checkingBridge;

  /// No description provided for @addRepository.
  ///
  /// In en, this message translates to:
  /// **'Add repository'**
  String get addRepository;

  /// No description provided for @addRepositoryDetail.
  ///
  /// In en, this message translates to:
  /// **'Register the original Aniyomi-compatible extension repository URL.'**
  String get addRepositoryDetail;

  /// No description provided for @installExtension.
  ///
  /// In en, this message translates to:
  /// **'Install extension APK'**
  String get installExtension;

  /// No description provided for @installExtensionDetail.
  ///
  /// In en, this message translates to:
  /// **'Download and validate package metadata, version and signing fingerprint.'**
  String get installExtensionDetail;

  /// No description provided for @loadSource.
  ///
  /// In en, this message translates to:
  /// **'Load source'**
  String get loadSource;

  /// No description provided for @loadSourceDetail.
  ///
  /// In en, this message translates to:
  /// **'Load the extension with a child-first class loader and resolve its factory.'**
  String get loadSourceDetail;

  /// No description provided for @callMethods.
  ///
  /// In en, this message translates to:
  /// **'Call source methods'**
  String get callMethods;

  /// No description provided for @callMethodsDetail.
  ///
  /// In en, this message translates to:
  /// **'Expose browse, search, details, chapter, page and stream operations to Flutter.'**
  String get callMethodsDetail;

  /// No description provided for @library.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get library;

  /// No description provided for @reader.
  ///
  /// In en, this message translates to:
  /// **'Reader'**
  String get reader;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'hi', 'te'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'hi':
      return AppLocalizationsHi();
    case 'te':
      return AppLocalizationsTe();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
