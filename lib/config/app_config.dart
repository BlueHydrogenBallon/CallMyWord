import 'dart:ui';

/// The languages the app can be played in. Each one sets both the menus and
/// the words of new games.
enum AppLanguage {
  english(dictionary: 'english', nativeName: 'English', localeCode: 'en'),
  greek(dictionary: 'greek', nativeName: 'Ελληνικά', localeCode: 'el');

  const AppLanguage({
    required this.dictionary,
    required this.nativeName,
    required this.localeCode,
  });

  /// Its name on the server
  final String dictionary;

  /// Its name in the language itself
  final String nativeName;

  final String localeCode;

  String get flagAsset => 'assets/images/flags/$dictionary.png';

  static AppLanguage? fromDictionary(String? dictionary) {
    for (final language in values) {
      if (language.dictionary == dictionary) return language;
    }
    return null;
  }
}

/// The player's language. Only language_provider.dart changes it; widgets that
/// stay on screen while it changes must watch `languageProvider`.
AppLanguage appLanguage = AppLanguage.english;

bool get kIsGreek => appLanguage == AppLanguage.greek;

/// Optional first language of a build, instead of the phone's:
///   flutter run --dart-define=DICTIONARY=greek
const kBuildDictionary = String.fromEnvironment('DICTIONARY');

/// The language to start in: the player's last choice, else the build's,
/// else the phone's, else English.
AppLanguage initialLanguage({
  String? saved,
  String build = kBuildDictionary,
  required Locale phoneLocale,
}) {
  final chosen =
      AppLanguage.fromDictionary(saved) ?? AppLanguage.fromDictionary(build);
  if (chosen != null) return chosen;
  for (final language in AppLanguage.values) {
    if (language.localeCode == phoneLocale.languageCode) return language;
  }
  return AppLanguage.english;
}
