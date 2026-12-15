import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:timefit_native/app/theme/app_theme.dart';
import 'package:timefit_native/core/database/app_database.dart';
import 'package:timefit_native/core/database/local_repository_session.dart';
import 'package:timefit_native/features/chat/application/composer_controller.dart';
import 'package:timefit_native/features/chat/application/outbox/outbox_worker.dart';
import 'package:timefit_native/features/chat/application/outbox/production_chat_executor.dart';
import 'package:timefit_native/features/chat/application/outbox/retry_policy.dart';
import 'package:timefit_native/features/chat/application/send_message.dart';
import 'package:timefit_native/features/chat/data/message_repository_impl.dart';
import 'package:timefit_native/features/chat/domain/schedule_preview.dart';
import 'package:timefit_native/features/chat/infrastructure/production_chat_transport.dart';
import 'package:timefit_native/features/chat/presentation/chat_screen.dart';
import 'package:timefit_native/features/chat/presentation/widgets/grounding_result.dart';

void main() {
  if (!kDebugMode || !const bool.fromEnvironment('TIMEFIT_SCHEDULE_TEST')) {
    throw StateError('Local schedule fixture required');
  }
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AX chat opens the selected date in the local TimeFit site', (
    tester,
  ) async {
    final origin = Uri.parse(
      const String.fromEnvironment('TIMEFIT_SCHEDULE_ORIGIN'),
    );
    expect(origin.scheme, 'https');
    expect(origin.host, '127.0.0.1');
    final tls = SecurityContext(withTrustedRoots: true)
      ..setTrustedCertificatesBytes(
        base64Decode(const String.fromEnvironment('TIMEFIT_SCHEDULE_CA')),
      );
    final scope = ProductionChatScope(
      tenantId: const String.fromEnvironment('TIMEFIT_SCHEDULE_ORG'),
      conversationId: const String.fromEnvironment('TIMEFIT_SCHEDULE_ROOM'),
    );
    final api = ProductionChatTransport(
      origin: origin,
      allowedHosts: {origin.authority},
      accessToken: () async =>
          const String.fromEnvironment('TIMEFIT_SCHEDULE_TOKEN'),
      clientFactory: () => HttpClient(context: tls),
    );
    const firstDay = String.fromEnvironment('TIMEFIT_SCHEDULE_DAY');
    const workplace = String.fromEnvironment('TIMEFIT_SCHEDULE_WORKPLACE');
    const staff = int.fromEnvironment('TIMEFIT_SCHEDULE_COUNT');
    const shifts = int.fromEnvironment('TIMEFIT_SCHEDULE_SHIFTS');
    final db = AppDatabase(NativeDatabase.memory());
    DateTime clock() => DateTime.now().toUtc();
    var messageNumber = 0;
    String requestIdAt(int index) =>
        '00000000-0000-4000-8000-${index.toString().padLeft(12, '0')}';
    await tester.runAsync(() async {
      final now = clock();
      await db
          .into(db.localConversations)
          .insert(
            LocalConversationsCompanion.insert(
              id: scope.conversationId,
              serverCreatedAt: now,
              serverUpdatedAt: now,
              lastSyncedAt: now,
            ),
          );
    });
    final repository = MessageRepositoryImpl(
      database: db,
      showProductionOutcomes: true,
    );
    final composer = ComposerController(
      conversationId: scope.conversationId,
      submitter: SendMessage(
        database: db,
        clock: clock,
        clientMessageId: () => requestIdAt(++messageNumber),
      ),
    );
    final worker = OutboxWorker(
      dao: db.outboxDao,
      scope: 'loopback-schedule-preview',
      clock: clock,
      retryPolicy: RetryPolicy(() => 0.5),
      executor: ProductionChatExecutor(
        database: db,
        session: LocalRepositorySession.forDatabase(db),
        api: api,
        scope: scope,
        isCurrentSession: () => true,
        clock: clock,
      ),
    );
    GroundedChatResult? lastRead;
    var reads = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ChatScreen.repository(
          title: '버터빌라 AX',
          repository: repository,
          conversationId: scope.conversationId,
          composerController: composer,
          onOpenGrounding: (request, reference) async {
            lastRead = await api.openGrounding(scope, request, reference);
            reads++;
            return lastRead;
          },
        ),
      ),
    );
    Future<void> waitFor(bool Function() done, String reason) async {
      final deadline = DateTime.now().add(const Duration(seconds: 28));
      while (!done() && DateTime.now().isBefore(deadline)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(done(), isTrue, reason: reason);
    }

    Future<void> submit(String prompt, String expectedDate) async {
      final beforeRead = reads;
      await tester.enterText(find.byType(TextField), prompt);
      await tester.pump();
      await tester.tap(find.byTooltip('메시지 보내기'));
      await tester.pump();
      await waitFor(
        () => !composer.isSubmitting,
        'The chat question was queued',
      );
      expect(composer.lastError, isNull);
      await tester.runAsync(worker.wake);
      await waitFor(
        () => reads > beforeRead && lastRead?.preview?.date == expectedDate,
        'The question returned a preview for $expectedDate',
      );
      expect(lastRead?.preview?.workplace, workplace);
      expect(lastRead?.preview?.organizationId, scope.tenantId);
      expect(find.textContaining('$workplace · $expectedDate'), findsWidgets);
    }

    try {
      await submit('${int.parse(firstDay.substring(8))}일 근무표 보여 줘', firstDay);
      expect(lastRead?.answer, contains('근무 예정 인원 ${staff}명'));
      expect(lastRead?.answer, contains('근무 일정 ${shifts}건'));
      final beforeOpen = reads;
      final button = find.descendant(
        of: find.byWidgetPredicate(
          (widget) =>
              widget is GroundingResult &&
              widget.requestId == requestIdAt(messageNumber),
        ),
        matching: find.text('TimeFit 상세 보기'),
      );
      await waitFor(
        () => button.evaluate().length == 1,
        'The detail action is in the latest card',
      );
      await tester.ensureVisible(button);
      await tester.tap(button);
      debugPrint('TIMEFIT_SCHEDULE_PREVIEW_TAPPED');
      await tester.pump();
      await waitFor(
        () => reads > beforeOpen,
        'Tapping the detail action rechecked the same result',
      );
      expect(lastRead?.preview?.detailUrl().queryParameters, {
        'axView': 'schedule',
        'organization': scope.tenantId,
        'date': firstDay,
      });
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 3)),
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        composer.dispose();
        await db.close();
      });
    }
  });
}
