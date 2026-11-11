import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:qoima/data/services/whatsapp_admin_service.dart';
import 'package:qoima/theme/app_theme.dart';
import 'package:qoima/ui/superadmin/whatsapp_bot_card.dart';

/// WhatsApp бот карточкасының күйлері (жалған API — желісіз).
class FakeApi implements WhatsappAdminApi {
  WaBotStatus current;
  final List<String> calls = [];
  Completer<WaBotStatus>? statusGate; // жүктелу күйін ұстап тұру үшін
  WaAdminFailure? statusError;
  WaAdminFailure? pairError;
  Duration codeTtl = const Duration(minutes: 3);

  FakeApi(this.current);

  @override
  Future<WaBotStatus> status() async {
    calls.add('status');
    if (statusGate != null) return statusGate!.future;
    if (statusError != null) throw statusError!;
    return current;
  }

  @override
  Future<WaPairCode> pair(String phone) async {
    calls.add('pair:$phone');
    if (pairError != null) throw pairError!;
    current = WaBotStatus(ready: current.ready, phone: current.phone, pairing: 'waiting', pairingPhone: phone);
    return WaPairCode(code: 'QWER5678', expiresAt: DateTime.now().add(codeTtl));
  }

  WaAdminFailure? qrError;
  String qrNow = '2@qr-one';

  @override
  Future<WaPairQr> pairQr() async {
    calls.add('pairQr');
    if (qrError != null) throw qrError!;
    current = WaBotStatus(ready: current.ready, phone: current.phone, pairing: 'waiting', mode: 'qr', qr: qrNow);
    return WaPairQr(qr: qrNow, expiresAt: DateTime.now().add(codeTtl));
  }

  @override
  Future<WaBotStatus> cancel() async {
    calls.add('cancel');
    current = WaBotStatus(ready: current.ready, phone: current.phone);
    return current;
  }

  @override
  Future<WaBotStatus> logout() async {
    calls.add('logout');
    current = const WaBotStatus(ready: false);
    return current;
  }
}

Widget _host(FakeApi api) => MaterialApp(
      theme: AppTheme.theme,
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: WhatsappBotCard(api: api, pollInterval: const Duration(milliseconds: 500)),
        ),
      ),
    );

const _old = WaBotStatus(ready: true, phone: '77011112233');

Future<void> _openFormAndPair(WidgetTester tester, String phone) async {
  await tester.tap(find.byKey(const Key('wa-change')));
  await tester.pump();
  await tester.enterText(find.byKey(const Key('wa-phone-field')), phone);
  await tester.tap(find.byKey(const Key('wa-get-code')));
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('loading → ready with the current number', (tester) async {
    final api = FakeApi(_old)..statusGate = Completer();
    await tester.pumpWidget(_host(api));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    api.statusGate!.complete(_old);
    api.statusGate = null;
    await tester.pump();
    expect(find.byKey(const Key('wa-phone')), findsOneWidget);
    expect(find.text('+77011112233'), findsOneWidget);
    expect(find.byKey(const Key('wa-logout')), findsOneWidget);
  });

  testWidgets('status error is shown (not hidden as "off") with retry', (tester) async {
    final api = FakeApi(_old)..statusError = WaAdminFailure('bot_unavailable', 'Бот сервері қолжетімсіз');
    await tester.pumpWidget(_host(api));
    await tester.pump();
    expect(find.text('Бот сервері қолжетімсіз'), findsOneWidget);
  });

  testWidgets('invalid number is rejected locally', (tester) async {
    final api = FakeApi(_old);
    await tester.pumpWidget(_host(api));
    await tester.pump();
    await _openFormAndPair(tester, '79991234567');
    expect(api.calls.where((c) => c.startsWith('pair')), isEmpty);
    expect(find.byKey(const Key('wa-code')), findsNothing);
  });

  testWidgets('pair → big code + countdown → polling → success', (tester) async {
    final api = FakeApi(_old);
    await tester.pumpWidget(_host(api));
    await tester.pump();
    await _openFormAndPair(tester, '87024445566');

    expect(api.calls, contains('pair:77024445566'));
    expect(find.text('QWER-5678'), findsOneWidget);
    expect(find.byKey(const Key('wa-copy')), findsOneWidget);
    expect(find.byKey(const Key('wa-countdown')), findsOneWidget);

    // бот жаңа нөмірді қосты
    api.current = const WaBotStatus(ready: true, phone: '77024445566');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.byKey(const Key('wa-code')), findsNothing, reason: 'code dropped after success');
    expect(find.textContaining('77024445566'), findsWidgets);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

    final polls = api.calls.where((c) => c == 'status').length;
    await tester.pump(const Duration(seconds: 3));
    expect(api.calls.where((c) => c == 'status').length, polls, reason: 'polling stopped after success');
  });

  testWidgets('bot reports failure → error, old number stays', (tester) async {
    final api = FakeApi(_old);
    await tester.pumpWidget(_host(api));
    await tester.pump();
    await _openFormAndPair(tester, '77024445566');
    api.current = const WaBotStatus(ready: true, phone: '77011112233', pairing: 'failed', error: 'TIMEOUT');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.byKey(const Key('wa-code')), findsNothing);
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    expect(find.text('+77011112233'), findsOneWidget);
  });

  testWidgets('countdown reaching zero ends the pairing on the client too', (tester) async {
    final api = FakeApi(_old)..codeTtl = const Duration(seconds: 2);
    await tester.pumpWidget(_host(api));
    await tester.pump();
    await _openFormAndPair(tester, '77024445566');
    expect(find.byKey(const Key('wa-code')), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.byKey(const Key('wa-code')), findsNothing);
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
  });

  testWidgets('cancel calls the API and hides the code', (tester) async {
    final api = FakeApi(_old);
    await tester.pumpWidget(_host(api));
    await tester.pump();
    await _openFormAndPair(tester, '77024445566');
    await tester.tap(find.byKey(const Key('wa-cancel')));
    await tester.pump();
    await tester.pump();
    expect(api.calls, contains('cancel'));
    expect(find.byKey(const Key('wa-code')), findsNothing);
  });

  testWidgets('server error on pair (429) is shown', (tester) async {
    final api = FakeApi(_old)..pairError = WaAdminFailure('too_soon', 'Қайталау 17 секундтан кейін');
    await tester.pumpWidget(_host(api));
    await tester.pump();
    await _openFormAndPair(tester, '77024445566');
    expect(find.text('Қайталау 17 секундтан кейін'), findsOneWidget);
    expect(find.byKey(const Key('wa-code')), findsNothing);
  });

  testWidgets('logout asks for confirmation', (tester) async {
    final api = FakeApi(_old);
    await tester.pumpWidget(_host(api));
    await tester.pump();
    await tester.tap(find.byKey(const Key('wa-logout')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wa-logout-confirm')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('logout'));
    expect(find.byKey(const Key('wa-phone')), findsNothing);
  });

  testWidgets('polling stops when the screen is closed', (tester) async {
    final api = FakeApi(_old);
    await tester.pumpWidget(_host(api));
    await tester.pump();
    await _openFormAndPair(tester, '77024445566');
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final n = api.calls.length;
    await tester.pump(const Duration(seconds: 3));
    expect(api.calls.length, n);
  });

  testWidgets('QR: no number needed, QR shown and refreshed, scan → ready with the new number', (tester) async {
    final api = FakeApi(_old);
    await tester.pumpWidget(_host(api));
    await tester.pump();
    await tester.tap(find.byKey(const Key('wa-change')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('wa-get-qr')));
    await tester.pump();
    await tester.pump();
    expect(api.calls, contains('pairQr'));
    expect(api.calls.any((c) => c.startsWith('pair:')), isFalse, reason: 'QR mode sends no number');
    expect(find.byKey(const ValueKey('wa-qr:2@qr-one')), findsOneWidget);
    expect(find.byKey(const Key('wa-code')), findsNothing);
    expect(find.text('Идёт смена номера'), findsOneWidget);

    // WhatsApp rotates the QR → the widget picks it up from status
    api.current = const WaBotStatus(ready: true, phone: '77011112233', pairing: 'waiting', mode: 'qr', qr: '2@qr-two');
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('wa-qr:2@qr-two')), findsOneWidget);

    // scanned: the bot now runs on the number that scanned
    api.current = const WaBotStatus(ready: true, phone: '77024445566', pairing: 'idle', mode: 'qr');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.byType(QrImageView), findsNothing);
    expect(find.textContaining('77024445566'), findsWidgets);
    expect(find.textContaining('Готово'), findsOneWidget);
  });

  testWidgets('QR: not scanned in time → clear message, old number stays', (tester) async {
    final api = FakeApi(_old);
    await tester.pumpWidget(_host(api));
    await tester.pump();
    await tester.tap(find.byKey(const Key('wa-change')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('wa-get-qr')));
    await tester.pump();
    await tester.pump();
    api.current = const WaBotStatus(ready: true, phone: '77011112233', pairing: 'failed', mode: 'qr', error: 'TIMEOUT');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('Время вышло — QR не отсканирован. Старый номер остался.'), findsOneWidget);
  });

  testWidgets('code refused by WhatsApp → error suggests QR', (tester) async {
    final api = FakeApi(_old)
      ..pairError = WaAdminFailure('pair_code_timeout', 'WhatsApp код бермеді. QR арқылы қосып көріңіз.');
    await tester.pumpWidget(_host(api));
    await tester.pump();
    await _openFormAndPair(tester, '77024445566');
    expect(find.textContaining('QR арқылы қосып көріңіз'), findsOneWidget);
    expect(find.byKey(const Key('wa-get-qr')), findsOneWidget, reason: 'QR button is right there');
  });
}
