import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timefit_native/core/database/local_repository_session.dart';
import 'package:timefit_native/features/chat/application/chat_connection_controller.dart';
import 'package:timefit_native/features/chat/application/chat_session_coordinator.dart';
import 'package:timefit_native/features/chat/authenticated/authenticated_chat_backend.dart';
import 'package:timefit_native/features/chat/authenticated/authenticated_chat_resources.dart';
import 'package:timefit_native/features/chat/authenticated/authenticated_chat_workspace.dart';
import 'package:timefit_native/features/chat/infrastructure/production_chat_transport.dart';
import 'package:timefit_native/features/chat/presentation/chat_screen.dart';
import 'package:timefit_native/features/chat/presentation/chat_session_gate.dart';
import 'package:timefit_native/features/home/presentation/widgets/ax_mobile_home.dart';

const _organization = '합성 테스트 사업장';
const _tenant = '11111111-1111-4111-8111-111111111111';
const _room = '22222222-2222-4222-8222-222222222222';

void main() {
  testWidgets('authenticated home and room share a draft and submit it once', (
    tester,
  ) async {
    final identity = ChatAuthIdentity(
      subject: '33333333-3333-4333-8333-333333333333',
      sessionId: '44444444-4444-4444-8444-444444444444',
    );
    final grant = VerifiedChatGrant.decode(
      {
        'schemaVersion': 1,
        'active': true,
        'subject': identity.subject,
        'sessionId': identity.sessionId,
        'tenantId': _tenant,
        'conversationId': _room,
        'membershipGrantId': '55555555-5555-4555-8555-555555555555',
        'membershipRevision': 1,
        'conversationGrantId': '66666666-6666-4666-8666-666666666666',
        'conversationRevision': 1,
      },
      identity: identity,
      organizationId: _tenant,
      conversationId: _room,
    );
    final api = _RecordedChatApi();
    final resources = (await tester.runAsync(() async {
      final directory = await Directory.systemTemp.createTemp('ax-workspace-');
      addTearDown(() => directory.delete(recursive: true));
      return AuthenticatedChatResources.open(
        directory: directory,
        session: LocalRepositorySession(),
        grant: grant,
        api: api,
        isCurrentSession: () => true,
        isAppForeground: () => true,
      );
    }))!;
    addTearDown(resources.closePreservingData);
    resources.connection.update(
      phase: ChatConnectionPhase.connected,
      rpcAvailable: true,
    );
    resources.composer.updateDraft('이전에 대화방에서 쓰던 내용');
    final session = _ActiveSession();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: ChatSessionGate(
          coordinator: session,
          child: AuthenticatedChatWorkspace(
            resources: resources,
            organizationName: _organization,
            onSignOut: () async {},
          ),
        ),
      ),
    );

    final field = find.byType(TextField);
    final roomField = find.descendant(
      of: find.byType(ChatScreen),
      matching: field,
    );
    String draft(Finder editor) =>
        tester.widget<TextField>(editor).controller!.text;
    expect(draft(field), '이전에 대화방에서 쓰던 내용');
    await tester.enterText(field, '홈에서 쓴 첫 줄\n둘째 줄');
    await tester.tap(find.byTooltip('채팅 목록'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_organization));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(draft(roomField), '홈에서 쓴 첫 줄\n둘째 줄');

    const edited = '대화방에서 고친 첫 줄\n둘째 줄';
    await tester.enterText(roomField, edited);
    await tester.tap(find.byTooltip('뒤로 가기'));
    await tester.pumpAndSettle();
    expect(draft(field), edited);
    expect(resources.composer.draft, edited);
    expect(resources.composer.canSubmit, isTrue);
    expect(api.sent, isEmpty);

    expect(find.byTooltip('메시지 보내기').hitTestable(), findsOneWidget);
    final send = tester.widget<AxMobileHome>(find.byType(AxMobileHome)).onSend;
    await tester.runAsync(() async {
      send();
      send();
      expect(resources.composer.isSubmitting, isTrue);
      await resources.composer.submit();
      await resources.wake();
    });
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(draft(roomField), isEmpty);
    final rows = (await tester.runAsync(
      () => resources.repository.readCachedMessages(_room),
    ))!;
    expect(rows.map((row) => row.body), [edited, '저장된 답변']);
    expect(api.sent, [edited]);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });
}

final class _ActiveSession extends ChangeNotifier
    implements ChatSessionGateCoordinator {
  @override
  LocalChatSessionState get state => LocalChatSessionState.active;

  @override
  Future<void> retryCleanup() async {}
}

final class _RecordedChatApi implements ProductionChatApi {
  final sent = <String>[];
  ProductionChatTurn? result;

  @override
  Future<ProductionChatTurn?> lookup(
    ProductionChatScope scope,
    String requestId,
  ) async => result?.requestId == requestId ? result : null;

  @override
  Future<ProductionChatTurn> send(
    ProductionChatScope scope,
    String requestId,
    String body,
  ) async {
    sent.add(body);
    return result = ProductionChatTurn(
      sequence: 1,
      requestId: requestId,
      assistantId: '77777777-7777-4777-8777-777777777777',
      bodySha256: productionBodyDigest(body),
      state: 'complete',
      answer: '저장된 답변',
    );
  }
}
