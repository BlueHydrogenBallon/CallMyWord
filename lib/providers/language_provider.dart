import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';

const _savedLanguageKey = 'language';

/// The player's language
final languageProvider =
    NotifierProvider<LanguageNotifier, AppLanguage>(LanguageNotifier.new);

/// Set the language to start in. Call before the first frame.
Future<void> loadLanguage() async {
  String? saved;
  try {
    final preferences = await SharedPreferences.getInstance();
    saved = preferences.getString(_savedLanguageKey);
  } catch (e) {
    debugPrint('Error loading the language: $e');
  }
  appLanguage = initialLanguage(
    saved: saved,
    phoneLocale: PlatformDispatcher.instance.locale,
  );
}

class LanguageNotifier extends Notifier<AppLanguage> {
  @override
  AppLanguage build() => appLanguage;

  /// Switch language now, and remember it on this device.
  Future<void> select(AppLanguage language) async {
    appLanguage = language;
    state = language;
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_savedLanguageKey, language.dictionary);
    } catch (e) {
      debugPrint('Error saving the language: $e');
    }
  }
}
