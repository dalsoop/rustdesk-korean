import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/crosswall.dart';
import 'package:flutter_hbb/desktop/pages/crosswall_session.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _session({required bool active, VoidCallback? onAccept, required VoidCallback onEnd}) =>
    MaterialApp(
      home: Scaffold(
        // About the manager window's content area (showCrosswallWindow, minus the title bar).
        body: Center(
          child: SizedBox(
            width: 400,
            height: 340,
            child: CrosswallSession(
              translate: (s) => s,
              peerId: '123456789',
              active: active,
              onAccept: onAccept,
              onEnd: onEnd,
            ),
          ),
        ),
      ),
    );

void main() {
  test('only the Linux core named CrosswallSupport is Crosswall', () {
    expect(isCrosswallAppName('CrosswallSupport', linux: true), isTrue);
    expect(isCrosswallAppName('CrosswallSupport', linux: false), isFalse);
    expect(isCrosswallAppName('RustDesk', linux: true), isFalse);
    expect(isCrosswallAppName('RustDeskPublic', linux: true), isFalse);
    expect(isCrosswallAppName('crosswallsupport', linux: true), isFalse);
  });

  test('a click is offered only for one lone remote-desktop request', () {
    expect(crosswallCanAccept(remoteDesktop: true, pending: 1), isTrue);
    expect(crosswallCanAccept(remoteDesktop: true, pending: 2), isFalse);
    expect(crosswallCanAccept(remoteDesktop: true, pending: 0), isFalse);
    expect(crosswallCanAccept(remoteDesktop: false, pending: 1), isFalse);
  });

  test('source notices name only our products', () {
    const tag = 'https://github.com/dalsoop/rustdesk-korean/tree/1.5.5-ko.31';
    expect(sourceNoticeName('[Crosswall Support · automated AGPL-3.0 source notice] $tag'),
        kCrosswallDisplayName);
    expect(sourceNoticeName('[GUJO Rustdesk · automated AGPL-3.0 source notice] $tag'),
        'GUJO Rustdesk');
    expect(sourceNoticeName('[Other · automated AGPL-3.0 source notice] $tag'), isNull);
    expect(sourceNoticeName('Crosswall Support · automated AGPL-3.0 source notice $tag'), isNull);
  });

  testWidgets('a pending request can be declined and accepted', (tester) async {
    var accepted = 0, ended = 0;
    await tester.pumpWidget(
        _session(active: false, onAccept: () => accepted++, onEnd: () => ended++));
    expect(find.text('Disconnect'), findsNothing);
    expect(find.text('crosswall_prompt_warning'), findsOneWidget);
    expect(find.text('crosswall_requester_id: 123456789'), findsOneWidget);
    await tester.tap(find.text('Accept'));
    await tester.tap(find.text('Decline'));
    expect((accepted, ended), (1, 1));
  });

  testWidgets('a request that may not be accepted offers no Accept', (tester) async {
    await tester.pumpWidget(_session(active: false, onAccept: null, onEnd: () {}));
    expect(find.text('Accept'), findsNothing);
    expect(find.text('Decline'), findsOneWidget);
    expect(find.text('Connection not allowed'), findsOneWidget);
  });

  testWidgets('an active session always shows the local end control', (tester) async {
    var ended = 0;
    await tester.pumpWidget(_session(active: true, onAccept: () {}, onEnd: () => ended++));
    expect(find.text('Accept'), findsNothing);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('crosswall_prompt_warning'), findsNothing);
    await tester.tap(find.text('Disconnect'));
    expect(ended, 1);
  });
}
