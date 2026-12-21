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
    expect(sourceNoticeName('[GUJO RustDesk · automated AGPL-3.0 source notice] $tag'),
        'GUJO RustDesk');
    expect(sourceNoticeName('[GUJO Rustdesk · automated AGPL-3.0 source notice] $tag'),
        'GUJO Rustdesk');
    expect(sourceNoticeName('[Other · automated AGPL-3.0 source notice] $tag'), isNull);
    expect(sourceNoticeName('Crosswall Support · automated AGPL-3.0 source notice $tag'), isNull);
  });

  test('source toast is skipped only for the exact same release tag', () {
    const ko43 = 'https://github.com/dalsoop/rustdesk-korean/tree/1.5.5-ko.43';
    const ko42 = 'https://github.com/dalsoop/rustdesk-korean/tree/1.5.5-ko.42';
    expect(shouldToastPeerSource(ko43, ownSource: ko43), isFalse);
    expect(shouldToastPeerSource(ko42, ownSource: ko43), isTrue);
    expect(shouldToastPeerSource(ko43, ownSource: ''), isTrue);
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

  test('the request state parses strictly', () {
    final waiting = CrosswallRequest.parse('waiting 482917 42');
    expect(waiting.waiting, isTrue);
    expect(waiting.display, '482 917');
    expect(waiting.secondsLeft, 42);
    expect(CrosswallRequest.parse('paired').paired, isTrue);
    for (final bad in ['', 'idle', 'waiting 48291 42', 'waiting 482917', 'waiting abcdef 3',
        'waiting 482917 0', 'waiting 482917 -1']) {
      final r = CrosswallRequest.parse(bad);
      expect(r.waiting || r.paired, isFalse, reason: bad);
    }
  });

  Widget request(CrosswallRequest r, {bool refused = false, VoidCallback? onRequest,
          VoidCallback? onCancel}) =>
      MaterialApp(
        home: Scaffold(
          body: CrosswallRequestView(
            translate: (s) => s,
            request: r,
            refused: refused,
            onRequest: onRequest ?? () {},
            onCancel: onCancel ?? () {},
          ),
        ),
      );

  testWidgets('idle offers only the request button', (tester) async {
    var asked = 0;
    await tester.pumpWidget(request(const CrosswallRequest.idle(), onRequest: () => asked++));
    expect(find.byKey(const ValueKey('crosswall-code')), findsNothing);
    await tester.tap(find.text('crosswall_request_support'));
    expect(asked, 1);
    await tester.pumpWidget(request(const CrosswallRequest.idle(), refused: true));
    expect(find.text('crosswall_request_refused'), findsOneWidget);
  });

  testWidgets('a waiting request shows the code, the time left and Cancel', (tester) async {
    var cancelled = 0;
    await tester.pumpWidget(
        request(CrosswallRequest.parse('waiting 482917 42'), onCancel: () => cancelled++));
    expect(find.text('482 917'), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);
    expect(find.text('crosswall_code_left: 42 s'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    expect(cancelled, 1);
  });

  testWidgets('a used code is never shown again', (tester) async {
    await tester.pumpWidget(request(CrosswallRequest.parse('paired')));
    expect(find.byKey(const ValueKey('crosswall-code')), findsNothing);
    expect(find.text('crosswall_code_used'), findsOneWidget);
  });
}
