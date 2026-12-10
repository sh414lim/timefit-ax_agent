import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timefit_native/app/widgets/ax_hologram_composer.dart';
import 'package:timefit_native/core/database/app_database.dart';
import 'package:timefit_native/core/database/local_repository_session.dart';
import 'package:timefit_native/features/chat/application/composer_controller.dart';
import 'package:timefit_native/features/chat/application/send_message.dart';
import 'package:timefit_native/features/chat/domain/chat_message.dart';
import 'package:timefit_native/features/chat/infrastructure/production_chat_transport.dart';
import 'package:timefit_native/features/chat/presentation/chat_screen.dart';
import 'package:timefit_native/features/chat/presentation/widgets/chat_composer.dart';

void main() {
  testWidgets('blank is disabled and counter starts at 10000', (
    WidgetTester tester,
  ) async {
    final _FakeSubmitter submitter = _FakeSubmitter();
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: submitter,
    );
    addTearDown(controller.dispose);
    await _pumpComposer(tester, controller);

    expect(find.byTooltip('메시지 보내기'), findsOneWidget);
    expect(find.bySemanticsLabel('메시지 보내기'), findsOneWidget);
    expect(_sendButton(tester).onPressed, isNull);
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(_sendButton(tester).onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'a' * 9999);
    await tester.pump();
    expect(find.text('9999/12000'), findsNothing);
    await tester.enterText(find.byType(TextField), 'a' * 10000);
    await tester.pump();
    expect(find.text('10000/12000'), findsOneWidget);
    expect(_sendButton(tester).onPressed, isNotNull);
  });

  testWidgets('configured byte limit warns without truncating a Korean draft', (
    WidgetTester tester,
  ) async {
    final submitter = _FakeSubmitter();
    final controller = ComposerController(
      conversationId: 'conversation',
      submitter: submitter,
      draftByteLimit: 4096,
      draftFitsTransport: productionChatSendFitsFrame,
    );
    addTearDown(controller.dispose);
    await _pumpComposer(tester, controller);

    final exact = '${'가' * 1364}\n나';
    final oversized = '${exact}x';
    final field = find.byType(TextField);
    await tester.enterText(field, oversized);
    await tester.pump();
    expect(controller.draft, oversized);
    expect(find.text('메시지는 최대 4096바이트까지 보낼 수 있습니다.'), findsOneWidget);
    expect(_sendButton(tester).onPressed, isNull);
    expect(submitter.submitCalls, 0);

    await tester.enterText(field, exact);
    await tester.pump();
    expect(find.text('메시지는 최대 4096바이트까지 보낼 수 있습니다.'), findsNothing);
    expect(_sendButton(tester).onPressed, isNotNull);

    final escaped = '"' * 4096;
    await tester.enterText(field, escaped);
    await tester.pump();
    expect(controller.draft, escaped);
    expect(_sendButton(tester).onPressed, isNull);
    expect(find.text('전송할 수 있는 크기를 넘었습니다. 메시지를 나눠 보내 주세요.'), findsOneWidget);
  });

  testWidgets('send is disabled while a private attachment copy is pending', (
    WidgetTester tester,
  ) async {
    final _FakeSubmitter submitter = _FakeSubmitter();
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: submitter,
    );
    addTearDown(controller.dispose);
    controller.updateDraft('body');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatComposer(
            controller: controller,
            isSelectingAttachments: true,
            onAddAttachment: () {},
          ),
        ),
      ),
    );

    expect(_sendButton(tester).onPressed, isNull);
    await tester.tap(find.widgetWithIcon(IconButton, Icons.send));
    await tester.pump();
    expect(submitter.submitCalls, 0);
  });

  testWidgets('hologram composer surfaces both send limits', (tester) async {
    final submitter = _FakeSubmitter();
    final controller = ComposerController(
      conversationId: 'conversation',
      submitter: submitter,
      draftByteLimit: productionChatBodyByteLimit,
      draftFitsTransport: productionChatSendFitsFrame,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatComposer(controller: controller, hologram: true),
        ),
      ),
    );

    final composer = find.byType(AxHologramComposer);
    final field = find.byType(TextField);
    final exact = '${'가' * 1364}\n나';
    for (final (draft, message) in [
      ('${exact}x', '메시지는 최대 4096바이트까지 보낼 수 있습니다.'),
      ('"' * 4096, '전송할 수 있는 크기를 넘었습니다. 메시지를 나눠 보내 주세요.'),
    ]) {
      await tester.enterText(field, draft);
      await tester.pump();
      expect(controller.draft, draft);
      expect(find.text(message), findsOneWidget);
      expect(tester.widget<AxHologramComposer>(composer).onSend, isNull);
    }
    await tester.enterText(field, exact);
    await tester.pump();
    expect(tester.widget<AxHologramComposer>(composer).onSend, isNotNull);
    expect(submitter.submitCalls, 0);
  });

  testWidgets('draft mutation unlock refreshes send without another edit', (
    WidgetTester tester,
  ) async {
    final LocalRepositorySession session = LocalRepositorySession();
    addTearDown(session.dispose);
    final _MutationAttachmentSource source = _MutationAttachmentSource(session);
    addTearDown(source.close);
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      attachmentClientMessageId: 'draft',
      attachmentSource: source,
      submitter: _FakeSubmitter(),
    );
    addTearDown(controller.dispose);
    controller.updateDraft('body');
    final Completer<void> release = Completer<void>();
    Future<void>? removal;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatComposer(
            controller: controller,
            onRemoveQueuedAttachment: (_) {
              removal = session.withAttachmentDraftMutation('draft', () async {
                source.events.add(const <ComposerAttachment>[]);
                await release.future;
              });
              return removal!;
            },
          ),
        ),
      ),
    );
    source.events.add(const <ComposerAttachment>[
      ComposerAttachment(
        localId: 'local',
        contentType: 'application/pdf',
        state: ComposerAttachmentState.queued,
        bytesSent: 0,
        bytesTotal: 8,
      ),
    ]);
    await tester.pump();
    await tester.tap(find.byTooltip('로컬 첨부 제거'));
    await tester.pump();
    expect(_sendButton(tester).onPressed, isNull);
    expect(find.byTooltip('로컬 첨부 제거'), findsNothing);

    release.complete();
    await removal;
    await tester.pump();
    await tester.pump();

    expect(controller.canSubmit, isTrue);
    expect(_sendButton(tester).onPressed, isNotNull);
  });

  testWidgets('input is enforced at 12000 characters', (
    WidgetTester tester,
  ) async {
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: _FakeSubmitter(),
    );
    addTearDown(controller.dispose);
    await _pumpComposer(tester, controller);

    await tester.enterText(find.byType(TextField), 'a' * 12001);
    await tester.pump();

    expect(controller.characterCount, 12000);
    expect(find.text('12000/12000'), findsOneWidget);
    expect(_sendButton(tester).onPressed, isNotNull);
  });

  test('controller rejects a 12001 character draft', () async {
    final _FakeSubmitter submitter = _FakeSubmitter();
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: submitter,
    );
    addTearDown(controller.dispose);
    controller.updateDraft('a' * 12001);

    expect(controller.canSubmit, isFalse);
    await controller.submit();
    expect(submitter.submitCalls, 0);
  });

  test('length validation matches CRLF normalization and Unicode runes', () {
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: _FakeSubmitter(),
    );
    addTearDown(controller.dispose);

    controller.updateDraft('${'a' * 11999}\r\n');
    expect(controller.characterCount, 12000);
    expect(controller.canSubmit, isTrue);

    controller.updateDraft('${'a' * 11999}\r\n🙂');
    expect(controller.characterCount, 12001);
    expect(controller.canSubmit, isFalse);
  });

  testWidgets('active IME composition is preserved then limited on commit', (
    WidgetTester tester,
  ) async {
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: _FakeSubmitter(),
    );
    addTearDown(controller.dispose);
    await _pumpComposer(tester, controller);
    await tester.showKeyboard(find.byType(TextField));
    final String composingText = '${'a' * 12000}한';

    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: composingText,
        selection: TextSelection.collapsed(offset: composingText.length),
        composing: TextRange(
          start: composingText.length - 1,
          end: composingText.length,
        ),
      ),
    );
    await tester.pump();
    expect(controller.draft, composingText);
    expect(controller.characterCount, 12001);

    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: composingText,
        selection: TextSelection.collapsed(offset: composingText.length),
      ),
    );
    await tester.pump();
    expect(controller.characterCount, 12000);
    expect(controller.draft, 'a' * 12000);
  });

  test('double submit shares one future and creates one command', () async {
    final Completer<LocalTextCommand> pending = Completer<LocalTextCommand>();
    final _FakeSubmitter submitter = _FakeSubmitter(pending: pending);
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: submitter,
    );
    addTearDown(controller.dispose);
    controller.updateDraft('message');

    final Future<void> first = controller.submit();
    final Future<void> second = controller.submit();

    expect(identical(first, second), isTrue);
    expect(submitter.submitCalls, 1);
    pending.complete(_command(body: 'message'));
    await first;
    expect(controller.draft, isEmpty);
  });

  test('late success never clears text typed after submission', () async {
    final Completer<LocalTextCommand> pending = Completer<LocalTextCommand>();
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: _FakeSubmitter(pending: pending),
    );
    addTearDown(controller.dispose);
    controller.updateDraft('submitted');

    final Future<void> submission = controller.submit();
    controller.updateDraft('new draft');
    pending.complete(_command(body: 'submitted'));
    await submission;

    expect(controller.draft, 'new draft');
  });

  test('late failure never attaches an error to a newer draft', () async {
    final Completer<LocalTextCommand> pending = Completer<LocalTextCommand>();
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: _FakeSubmitter(pending: pending),
    );
    addTearDown(controller.dispose);
    controller.updateDraft('submitted');

    final Future<void> submission = controller.submit();
    controller.updateDraft('new draft');
    pending.completeError(StateError('old failure'));
    await expectLater(submission, throwsStateError);

    expect(controller.draft, 'new draft');
    expect(controller.lastError, isNull);
  });

  test('local transaction success clears the unchanged draft', () async {
    final AppDatabase database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: SendMessage(
        database: database,
        clock: () => DateTime.utc(2026, 10, 20),
        clientMessageId: () => 'client-1',
      ),
    );
    addTearDown(controller.dispose);
    controller.updateDraft('persist me');

    await controller.submit();

    expect(controller.draft, isEmpty);
    expect(await database.messageDao.getAll(), hasLength(1));
    expect(await database.outboxDao.getAll(), hasLength(1));
  });

  test('persistence uses the same normalized CRLF and rune boundary', () async {
    final AppDatabase database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final SendMessage submitter = SendMessage(
      database: database,
      clock: () => DateTime.utc(2026, 10, 20),
      clientMessageId: () => 'client-1',
    );
    final String accepted = '${'a' * 11998}\r\n🙂';

    final LocalTextCommand command = await submitter.submit(
      conversationId: 'conversation',
      bodyText: accepted,
    );

    expect(command.bodyText, '${'a' * 11998}\n🙂');
    expect(normalizedLocalTextLength(command.bodyText), 12000);
    await expectLater(
      submitter.submit(conversationId: 'conversation', bodyText: '$accepted🙂'),
      throwsArgumentError,
    );
    expect(await database.messageDao.getAll(), hasLength(1));
    expect(await database.outboxDao.getAll(), hasLength(1));
  });

  test('local transaction failure preserves input and creates no rows', () async {
    final AppDatabase database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    await database.customStatement(
      "CREATE TRIGGER reject_outbox BEFORE INSERT ON outbox_commands BEGIN SELECT RAISE(ABORT, 'fixture'); END",
    );
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: SendMessage(
        database: database,
        clock: () => DateTime.utc(2026, 10, 20),
        clientMessageId: () => 'client-1',
      ),
    );
    addTearDown(controller.dispose);
    controller.updateDraft('keep me');

    await expectLater(controller.submit(), throwsA(isA<SqliteException>()));

    expect(controller.draft, 'keep me');
    expect(controller.lastError, isA<SqliteException>());
    expect(await database.messageDao.getAll(), isEmpty);
    expect(await database.outboxDao.getAll(), isEmpty);
  });

  testWidgets('multiline composer remains visible with keyboard inset', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: _FakeSubmitter(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            viewInsets: EdgeInsets.only(bottom: 280),
          ),
          child: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: ChatComposer(controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.enterText(
      find.byType(TextField),
      List<String>.filled(8, 'multiline').join('\n'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChatComposer), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(ChatComposer)).height, lessThan(200));
  });

  testWidgets(
    'long draft compacts without data loss after landscape keyboard rotation',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final ComposerController controller = ComposerController(
        conversationId: 'conversation',
        submitter: _FakeSubmitter(),
      );
      addTearDown(controller.dispose);
      final String draft = List<String>.filled(464, '긴').join();

      Widget app({required Size size, required double keyboardInset}) =>
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                viewInsets: EdgeInsets.only(bottom: keyboardInset),
                textScaler: const TextScaler.linear(2),
              ),
              child: Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: ChatComposer(
                    controller: controller,
                    onAddAttachment: () {},
                  ),
                ),
              ),
            ),
          );

      await tester.pumpWidget(
        app(size: const Size(390, 700), keyboardInset: 0),
      );
      await tester.enterText(find.byType(TextField), draft);
      await tester.pump();
      expect(tester.getSize(find.byType(ChatComposer)).height, greaterThan(80));

      await tester.binding.setSurfaceSize(const Size(700, 320));
      tester.view.viewInsets = const FakeViewPadding(bottom: 180);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        app(size: const Size(700, 320), keyboardInset: 180),
      );
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(find.byType(TextField)).maxLines, isNull);
      expect(tester.takeException(), isNull);
      expect(controller.draft, draft);
      expect(find.text(draft), findsOneWidget);
      expect(
        tester
            .getSize(find.byKey(const ValueKey<String>('composer-input-row')))
            .height,
        lessThanOrEqualTo(80),
      );
      expect(_sendButton(tester).onPressed, isNotNull);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.attach_file),
            )
            .onPressed,
        isNotNull,
      );

      await tester.binding.setSurfaceSize(const Size(390, 700));
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpWidget(
        app(size: const Size(390, 700), keyboardInset: 0),
      );
      await tester.pumpAndSettle();
      expect(controller.draft, draft);
      expect(tester.takeException(), isNull);
    },
  );

  test('retry delegates the same client message identity', () async {
    final _FakeSubmitter submitter = _FakeSubmitter();
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: submitter,
    );
    addTearDown(controller.dispose);

    expect(await controller.retry('stable-client-id'), isTrue);
    expect(submitter.retriedIds, <String>['stable-client-id']);
  });

  test(
    'blocked session admission rejects new submit and retry mutations',
    () async {
      var mutationAllowed = false;
      final _FakeSubmitter submitter = _FakeSubmitter();
      final ComposerController controller = ComposerController(
        conversationId: 'conversation',
        submitter: submitter,
        mutationAdmission: () => mutationAllowed,
      );
      addTearDown(controller.dispose);
      controller.updateDraft('must stay local');

      expect(controller.canSubmit, isFalse);
      await controller.submit();
      expect(await controller.retry('blocked-client-id'), isFalse);

      expect(submitter.submitCalls, 0);
      expect(submitter.retriedIds, isEmpty);
      expect(controller.draft, 'must stay local');

      mutationAllowed = true;
      expect(controller.canSubmit, isTrue);
    },
  );

  test('mutation admitted before invalidation is allowed to drain', () async {
    var mutationAllowed = true;
    final Completer<LocalTextCommand> pending = Completer<LocalTextCommand>();
    final _FakeSubmitter submitter = _FakeSubmitter(pending: pending);
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: submitter,
      mutationAdmission: () => mutationAllowed,
    );
    addTearDown(controller.dispose);
    controller.updateDraft('already admitted');

    final Future<void> submission = controller.submit();
    expect(submitter.submitCalls, 1);
    mutationAllowed = false;
    pending.complete(_command(body: 'already admitted'));
    await submission;

    expect(submitter.submitCalls, 1);
    expect(controller.draft, isEmpty);
  });

  test('blocked session admission rejects failed attachment removal', () async {
    var mutationAllowed = true;
    final _GateAttachmentSource source = _GateAttachmentSource();
    addTearDown(source.close);
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      attachmentClientMessageId: 'attachment-draft',
      attachmentSource: source,
      submitter: _FakeSubmitter(),
      mutationAdmission: () => mutationAllowed,
    );
    addTearDown(controller.dispose);
    source.events.add(const <ComposerAttachment>[
      ComposerAttachment(
        localId: 'failed-local-id',
        contentType: 'application/pdf',
        state: ComposerAttachmentState.failed,
        bytesSent: 0,
        bytesTotal: 8,
      ),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(controller.hasFailedAttachment, isTrue);

    mutationAllowed = false;
    await controller.removeFailedAttachment('failed-local-id');

    expect(source.removedIds, isEmpty);
  });

  test(
    'failed attachment removal admitted before invalidation drains',
    () async {
      var mutationAllowed = true;
      final Completer<void> pending = Completer<void>();
      final _GateAttachmentSource source = _GateAttachmentSource(
        removePending: pending,
      );
      addTearDown(source.close);
      final ComposerController controller = ComposerController(
        conversationId: 'conversation',
        attachmentClientMessageId: 'attachment-draft',
        attachmentSource: source,
        submitter: _FakeSubmitter(),
        mutationAdmission: () => mutationAllowed,
      );
      addTearDown(controller.dispose);
      source.events.add(const <ComposerAttachment>[
        ComposerAttachment(
          localId: 'failed-local-id',
          contentType: 'application/pdf',
          state: ComposerAttachmentState.failed,
          bytesSent: 0,
          bytesTotal: 8,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);

      final Future<void> removal = controller.removeFailedAttachment(
        'failed-local-id',
      );
      expect(source.removedIds, <String>['failed-local-id']);
      mutationAllowed = false;
      pending.complete();
      await removal;

      expect(source.removedIds, <String>['failed-local-id']);
    },
  );

  test('rapid retry shares one future per command identity', () async {
    final Completer<bool> pending = Completer<bool>();
    final _FakeSubmitter submitter = _FakeSubmitter(retryPending: pending);
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: submitter,
    );
    addTearDown(controller.dispose);

    final Future<bool> first = controller.retry('stable-client-id');
    final Future<bool> second = controller.retry('stable-client-id');

    expect(identical(first, second), isTrue);
    expect(submitter.retriedIds, <String>['stable-client-id']);
    pending.complete(true);
    expect(await first, isTrue);
  });

  test('failed retry can be attempted again', () async {
    final _FailOnceRetrySubmitter submitter = _FailOnceRetrySubmitter();
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: submitter,
    );
    addTearDown(controller.dispose);

    await expectLater(controller.retry('stable-client-id'), throwsStateError);
    expect(await controller.retry('stable-client-id'), isTrue);
    expect(submitter.retryCalls, 2);
  });

  testWidgets('failed bubble retries its existing client identity', (
    WidgetTester tester,
  ) async {
    final _FakeSubmitter submitter = _FakeSubmitter();
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: submitter,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          title: 'retry',
          conversationId: 'conversation',
          messages: Stream<List<ChatMessage>>.value(<ChatMessage>[
            ChatMessage(
              clientMessageId: 'failed-client-id',
              sequence: null,
              body: 'retry me',
              displayedAt: DateTime.utc(2026, 10, 20),
              isMine: true,
              deliveryState: MessageDeliveryState.failed,
            ),
          ]),
          composerController: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('다시 시도'));
    await tester.pump();

    expect(submitter.retriedIds, <String>['failed-client-id']);
  });

  testWidgets('received failed message never exposes retry', (
    WidgetTester tester,
  ) async {
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: _FakeSubmitter(),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          title: 'retry',
          conversationId: 'conversation',
          messages: Stream<List<ChatMessage>>.value(<ChatMessage>[
            ChatMessage(
              clientMessageId: 'received-id',
              sequence: null,
              body: 'system failure',
              displayedAt: DateTime.utc(2026, 10, 20),
              isMine: false,
              deliveryState: MessageDeliveryState.failed,
            ),
          ]),
          composerController: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('다시 시도'), findsNothing);
  });

  testWidgets('rapid send button taps create one submission', (
    WidgetTester tester,
  ) async {
    final Completer<LocalTextCommand> pending = Completer<LocalTextCommand>();
    final _FakeSubmitter submitter = _FakeSubmitter(pending: pending);
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: submitter,
    );
    addTearDown(controller.dispose);
    await _pumpComposer(tester, controller);
    await tester.enterText(find.byType(TextField), 'one command');
    await tester.pump();

    await tester.tap(find.byType(IconButton));
    await tester.tap(find.byType(IconButton));
    expect(submitter.submitCalls, 1);

    pending.complete(_command(body: 'one command'));
    await tester.pumpAndSettle();
    expect(controller.draft, isEmpty);
  });

  testWidgets('conversation switch rejects a reused mismatched controller', (
    WidgetTester tester,
  ) async {
    final _FakeSubmitter submitter = _FakeSubmitter();
    final ComposerController controller = ComposerController(
      conversationId: 'old-conversation',
      submitter: submitter,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          title: 'old',
          conversationId: 'old-conversation',
          messages: Stream<List<ChatMessage>>.value(const <ChatMessage>[]),
          composerController: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ChatComposer), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          title: 'new',
          conversationId: 'new-conversation',
          messages: Stream<List<ChatMessage>>.value(const <ChatMessage>[]),
          composerController: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChatComposer), findsNothing);
    expect(find.byTooltip('메시지 보내기'), findsNothing);
    expect(submitter.submitCalls, 0);
  });

  testWidgets('late completion from old conversation leaves new draft intact', (
    WidgetTester tester,
  ) async {
    final Completer<LocalTextCommand> oldPending =
        Completer<LocalTextCommand>();
    final ComposerController oldController = ComposerController(
      conversationId: 'old-conversation',
      submitter: _FakeSubmitter(pending: oldPending),
    );
    final ComposerController newController = ComposerController(
      conversationId: 'new-conversation',
      submitter: _FakeSubmitter(),
    );
    addTearDown(oldController.dispose);
    addTearDown(newController.dispose);
    oldController.updateDraft('old message');
    final Future<void> oldSubmission = oldController.submit();

    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          title: 'new',
          conversationId: 'new-conversation',
          messages: Stream<List<ChatMessage>>.value(const <ChatMessage>[]),
          composerController: newController,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'new draft');
    await tester.pump();

    oldPending.complete(
      const LocalTextCommand(
        id: 'old-id',
        conversationId: 'old-conversation',
        bodyText: 'old message',
      ),
    );
    await oldSubmission;
    await tester.pump();

    expect(newController.draft, 'new draft');
    expect(find.text('new draft'), findsOneWidget);
  });

  test(
    'empty attachment draft does not freeze later text submissions',
    () async {
      final _FakeSubmitter submitter = _FakeSubmitter();
      final ComposerController controller = ComposerController(
        conversationId: 'conversation',
        attachmentClientMessageId: 'attachment-draft',
        attachmentSource: const _EmptyAttachmentSource(),
        submitter: submitter,
      );
      addTearDown(controller.dispose);
      await Future<void>.delayed(Duration.zero);

      controller.updateDraft('first');
      await controller.submit();
      controller.updateDraft('second');
      await controller.submit();

      expect(submitter.submitCalls, 2);
    },
  );

  test('composer retry requeues the existing outbox identity', () async {
    final DateTime now = DateTime.utc(2026, 10, 20);
    final AppDatabase database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final ComposerController controller = ComposerController(
      conversationId: 'conversation',
      submitter: SendMessage(
        database: database,
        clock: () => now,
        clientMessageId: () => 'stable-client-id',
      ),
    );
    addTearDown(controller.dispose);
    controller.updateDraft('retry me');
    await controller.submit();
    final lease = (await database.outboxDao.claim(now, 'lease'))!;
    await database.outboxDao.finish(
      lease,
      now,
      state: 'failed_permanent',
      failures: 8,
      errorCode: 'retry_exhausted',
    );

    expect(await controller.retry('stable-client-id'), isTrue);
    final stored = (await database.outboxDao.getAll()).single;
    expect(stored.id, 'stable-client-id');
    expect(stored.clientRequestId, 'stable-client-id');
    expect(stored.state, 'queued');
  });
}

IconButton _sendButton(WidgetTester tester) =>
    tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.send));

Future<void> _pumpComposer(
  WidgetTester tester,
  ComposerController controller,
) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.bottomCenter,
        child: ChatComposer(controller: controller),
      ),
    ),
  ),
);

LocalTextCommand _command({required String body}) => LocalTextCommand(
  id: 'client-1',
  conversationId: 'conversation',
  bodyText: body,
);

final class _FakeSubmitter implements TextMessageSubmitter {
  _FakeSubmitter({this.pending, this.retryPending});

  final Completer<LocalTextCommand>? pending;
  final Completer<bool>? retryPending;
  int submitCalls = 0;
  final List<String> retriedIds = <String>[];

  @override
  Future<bool> retry(String commandId) async {
    retriedIds.add(commandId);
    return retryPending?.future ?? true;
  }

  @override
  Future<LocalTextCommand> submit({
    required String conversationId,
    required String bodyText,
  }) {
    submitCalls += 1;
    return pending?.future ??
        Future<LocalTextCommand>.value(_command(body: bodyText));
  }
}

final class _FailOnceRetrySubmitter implements TextMessageSubmitter {
  int retryCalls = 0;

  @override
  Future<bool> retry(String commandId) async {
    retryCalls += 1;
    if (retryCalls == 1) throw StateError('retry failed');
    return true;
  }

  @override
  Future<LocalTextCommand> submit({
    required String conversationId,
    required String bodyText,
  }) => throw UnimplementedError();
}

final class _EmptyAttachmentSource implements AttachmentComposerSource {
  const _EmptyAttachmentSource();

  @override
  Future<void> removeFailed({
    required String conversationId,
    required String clientMessageId,
    required String localId,
  }) async {}

  @override
  Stream<List<ComposerAttachment>> watch({
    required String conversationId,
    required String clientMessageId,
  }) => Stream<List<ComposerAttachment>>.value(const <ComposerAttachment>[]);
}

final class _MutationAttachmentSource
    implements AttachmentComposerSource, AttachmentDraftMutationState {
  _MutationAttachmentSource(this.session);

  final LocalRepositorySession session;
  final StreamController<List<ComposerAttachment>> events =
      StreamController<List<ComposerAttachment>>();

  bool isAttachmentDraftMutating(String clientMessageId) =>
      session.isAttachmentDraftMutating(clientMessageId);

  Future<void> close() => events.close();

  @override
  Future<void> removeFailed({
    required String conversationId,
    required String clientMessageId,
    required String localId,
  }) async {}

  @override
  Stream<List<ComposerAttachment>> watch({
    required String conversationId,
    required String clientMessageId,
  }) => events.stream;
}

final class _GateAttachmentSource implements AttachmentComposerSource {
  _GateAttachmentSource({this.removePending});

  final Completer<void>? removePending;
  final StreamController<List<ComposerAttachment>> events =
      StreamController<List<ComposerAttachment>>();
  final List<String> removedIds = <String>[];

  Future<void> close() => events.close();

  @override
  Future<void> removeFailed({
    required String conversationId,
    required String clientMessageId,
    required String localId,
  }) async {
    removedIds.add(localId);
    await removePending?.future;
  }

  @override
  Stream<List<ComposerAttachment>> watch({
    required String conversationId,
    required String clientMessageId,
  }) => events.stream;
}
