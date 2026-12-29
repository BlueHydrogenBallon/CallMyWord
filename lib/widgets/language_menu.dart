import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../config/app_strings.dart';
import '../providers/language_provider.dart';

/// A small flag of the current language. Tapping it lists the other ones.
class LanguageMenu extends ConsumerWidget {
  const LanguageMenu({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(languageProvider);

    // As an icon button, it is easy to hit although the flag is small
    return PopupMenuButton<AppLanguage>(
      tooltip: S.languageTooltip(current.nativeName),
      position: PopupMenuPosition.under,
      icon: LanguageFlag(current),
      onSelected: ref.read(languageProvider.notifier).select,
      itemBuilder: (context) => [
        for (final language in AppLanguage.values)
          if (language != current)
            PopupMenuItem(
              value: language,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LanguageFlag(language),
                  const SizedBox(width: 12),
                  Text(language.nativeName),
                ],
              ),
            ),
      ],
    );
  }
}

/// A flag, 15 pixels high
class LanguageFlag extends StatelessWidget {
  final AppLanguage language;

  const LanguageFlag(this.language, {super.key});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: Image.asset(
        language.flagAsset,
        height: 15,
        width: 22.5,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      ),
    );
  }
}
