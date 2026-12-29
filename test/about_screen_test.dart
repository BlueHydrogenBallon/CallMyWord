import 'package:call_my_word/config/app_strings.dart';
import 'package:call_my_word/config/word_list_licenses.dart';
import 'package:call_my_word/screens/about_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the home link is small and opens the credits', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(
      child: MaterialApp(
        home: Scaffold(body: Column(children: [AboutLink()])),
      ),
    ));
    expect(tester.getSize(find.byType(AboutLink)).height,
        lessThanOrEqualTo(48));

    await tester.tap(find.text(S.about));
    await tester.pumpAndSettle();
    expect(find.text(S.wiktionaryCredit), findsOneWidget);
    await tester.scrollUntilVisible(find.text(S.licenses), 100);
    expect(tester.takeException(), isNull);
  });

  test('the WordNet notice is on the licence page', () async {
    registerWordListLicenses();
    final entries = await LicenseRegistry.licenses.toList();
    final wordNet = entries.firstWhere((e) => e.packages.contains('WordNet'));
    expect(wordNet.paragraphs.map((p) => p.text).join(' '),
        contains('Princeton University'));
  });
}
