import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_strings.dart';
import '../providers/language_provider.dart';

/// Small link to the About screen, for the bottom of the home screen.
class AboutLink extends ConsumerWidget {
  const AboutLink({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(languageProvider); // Stays on screen when it changes
    return Center(
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: Colors.grey,
          textStyle: const TextStyle(fontSize: 12),
          visualDensity: VisualDensity.compact,
        ),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AboutScreen()),
        ),
        child: Text(S.about),
      ),
    );
  }
}

/// About the app: credits the word lists, as their licences require.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: Text(S.about)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(child: Image.asset('assets/images/logo.png', height: 80)),
            const SizedBox(height: 8),
            Text(
              S.appSubtitle,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(color: Colors.grey),
            ),
            const SizedBox(height: 24),
            Text(S.wordSources, style: textTheme.titleLarge),
            const SizedBox(height: 16),
            Text(S.greekWords, style: textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(S.wiktionaryCredit),
            _Links({
              'el.wiktionary.org': 'https://el.wiktionary.org',
              S.licenseCcBySa: 'https://creativecommons.org/licenses/by-sa/4.0/',
            }),
            const SizedBox(height: 16),
            Text(S.englishWords, style: textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(S.wordNetCredit),
            const _Links({
              'wordnet.princeton.edu': 'https://wordnet.princeton.edu',
            }),
            const SizedBox(height: 8),
            Text(S.wordFilterCredit),
            _Links({
              'LDNOOBW':
                  'https://github.com/LDNOOBW/List-of-Dirty-Naughty-Obscene-and-Otherwise-Bad-Words',
              S.licenseCcBy: 'https://creativecommons.org/licenses/by/4.0/',
            }),
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: 'Call My Word',
              ),
              child: Text(S.licenses, textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}

/// A row of web links, by label.
class _Links extends StatelessWidget {
  const _Links(this.links);

  final Map<String, String> links;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      children: [
        for (final link in links.entries)
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.only(right: 16),
              alignment: Alignment.centerLeft,
            ),
            onPressed: () => launchUrl(
              Uri.parse(link.value),
              mode: LaunchMode.externalApplication,
            ),
            child: Text(link.key),
          ),
      ],
    );
  }
}
