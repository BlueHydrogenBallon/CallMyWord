import 'package:call_my_word/services/share_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the invite message has the code and the address of the website', () {
    final message = ShareService().buildInviteMessage('ABC123');
    expect(message, contains('ABC123'));
    // The Firebase Hosting site: callmyword.web.app does not exist
    expect(message, contains('https://call-my-word-1634f.web.app'));
  });
}
