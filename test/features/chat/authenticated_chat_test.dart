import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timefit_native/features/chat/application/chat_connection_controller.dart';
import 'package:timefit_native/features/chat/application/chat_session_coordinator.dart';
import 'package:timefit_native/features/chat/authenticated/authenticated_chat_backend.dart';
import 'package:timefit_native/features/chat/authenticated/authenticated_chat_controller.dart';
import 'package:timefit_native/features/chat/authenticated/authenticated_chat_store.dart';
import 'package:timefit_native/features/chat/domain/schedule_preview.dart';
import 'package:timefit_native/features/chat/infrastructure/production_chat_transport.dart';

const subject = '11111111-1111-4111-8111-111111111111';
const sid = '22222222-2222-4222-8222-222222222222';
const tenant = '33333333-3333-4333-8333-333333333333';
const conversation = '44444444-4444-4444-8444-444444444444';
const assistant = '77777777-7777-4777-8777-777777777777';
final identity = ChatAuthIdentity(subject: subject, sessionId: sid);
final organization = ChatOrganization(id: tenant, name: '합성 테스트 조직');

Map<String, dynamic> grantValue({
  int revision = 1,
  String conversationId = conversation,
}) => {
  'schemaVersion': 1,
  'active': true,
  'subject': subject,
  'sessionId': sid,
  'tenantId': tenant,
  'conversationId': conversationId,
  'membershipGrantId': '55555555-5555-4555-8555-555555555555',
  'membershipRevision': revision,
  'conversationGrantId': '66666666-6666-4666-8666-666666666666',
  'conversationRevision': 1,
};

class Backend implements AuthenticatedChatBackend {
  ChatAuthIdentity? identityValue = identity;
  final events = StreamController<void>.broadcast(sync: true);
  Object? failure;
  Completer<void>? opening;
  int revision = 1;
  final openedIds = <String>[];
  @override
  String? get currentBinding => identityValue?.binding;
  @override
  Stream<void> get changes => events.stream;
  @override
  Future<ChatAuthIdentity?> verifyIdentity() async => identityValue;
  @override
  Future<void> signIn(String email, String password) async {
    identityValue = identity;
    events.add(null);
  }

  @override
  Future<void> signOut() async {
    identityValue = null;
    events.add(null);
  }

  @override
  Future<String?> accessToken(ChatAuthIdentity identity) async => null;
  @override
  Future<List<ChatOrganization>> organizations(
    ChatAuthIdentity identity,
  ) async => [organization];
  @override
  Future<VerifiedChatGrant> openConversation(
    ChatAuthIdentity identity,
    ChatOrganization organization,
    String conversationId,
  ) async {
    openedIds.add(conversationId);
    await opening?.future;
    if (failure != null) throw failure!;
    return VerifiedChatGrant.decode(
      grantValue(revision: revision, conversationId: conversationId),
      identity: identity,
      organizationId: organization.id,
      conversationId: conversationId,
    );
  }
}

class Api implements ProductionChatApi, GroundedChatApi {
  final turns = <String, ProductionChatTurn>{};
  int sends = 0;
  int lookups = 0;
  int groundingReads = 0;
  bool loseReceipt = false;
  ProductionChatFailure? lookupFailure;
  Future<GroundedChatResult?>? groundingResult;

  @override
  Future<GroundedChatResult?> openGrounding(
    ProductionChatScope scope,
    String requestId,
    String reference,
  ) async {
    groundingReads++;
    return await groundingResult;
  }

  @override
  Future<ProductionChatTurn?> lookup(
    ProductionChatScope scope,
    String requestId,
  ) async {
    lookups++;
    if (lookupFailure case final failure?) throw failure;
    return turns[requestId];
  }

  @override
  Future<ProductionChatTurn> send(
    ProductionChatScope scope,
    String requestId,
    String body,
  ) async {
    sends++;
    final turn = ProductionChatTurn(
      sequence: 1,
      requestId: requestId,
      assistantId: assistant,
      bodySha256: productionBodyDigest(body),
      state: 'complete',
      answer: '합성 응답',
    );
    turns[requestId] = turn;
    if (loseReceipt)
      throw const ProductionChatFailure(
        'production_transport_unavailable',
        commandSent: true,
      );
    return turn;
  }
}

void main() {
  test('only explicit HTTPS and a publishable client key are accepted', () {
    AuthenticatedChatConfiguration config(String key, String url) =>
        AuthenticatedChatConfiguration(
          supabaseOrigin: Uri.parse('https://xzcvgxnhospcedeebnsf.supabase.co'),
          publishableKey: key,
          chatOrigin: Uri.parse(url),
        );
    for (final key in [
      'sb_secret_synthetic',
      'ey.synthetic.jwt',
      'sb_publishable_',
    ]) {
      expect(() => config(key, 'https://example.test'), throwsFormatException);
    }
    const key = 'sb_publishable_synthetic_public_fixture';
    for (final url in [
      'http://example.test',
      'https://example.test/path',
      'https://user@example.test',
      'https://example.test?x=1',
    ]) {
      expect(() => config(key, url), throwsFormatException);
    }
    expect(config(key, 'https://example.test').chatOrigin.host, 'example.test');
    expect(
      config(key, 'https://example.test').modelProvider,
      ProductionChatModelProvider.openAiApi,
    );
  });

  test('QA provider requires isolated auth and a direct loopback endpoint', () {
    AuthenticatedChatConfiguration config({
      String auth = 'https://127.0.0.1:12345',
      String chat = 'https://127.0.0.1:23456',
      bool local = true,
      bool directory = false,
      ProductionChatModelProvider provider =
          ProductionChatModelProvider.delegatedSdk,
    }) => AuthenticatedChatConfiguration(
      supabaseOrigin: Uri.parse(auth),
      publishableKey: 'sb_publishable_synthetic_public_fixture',
      chatOrigin: Uri.parse(chat),
      useDirectory: directory,
      localQa: local,
      modelProvider: provider,
    );

    expect(config().modelProvider, ProductionChatModelProvider.delegatedSdk);
    expect(
      config(provider: ProductionChatModelProvider.openAiApi).modelProvider,
      ProductionChatModelProvider.openAiApi,
    );
    expect(() => config(directory: true), throwsFormatException);
    expect(
      () => config(chat: 'https://qa.example.test'),
      throwsFormatException,
    );
    expect(
      () => config(auth: 'https://xzcvgxnhospcedeebnsf.supabase.co'),
      throwsFormatException,
    );
    expect(
      () => config(
        local: false,
        auth: 'https://xzcvgxnhospcedeebnsf.supabase.co',
        chat: 'https://qa.example.test',
      ),
      throwsFormatException,
    );
  });

  test(
    'strict authority rejects forged binding, extra fields and noninteger revisions',
    () {
      VerifiedChatGrant decode(Map<String, dynamic> value) =>
          VerifiedChatGrant.decode(
            value,
            identity: identity,
            organizationId: tenant,
            conversationId: conversation,
          );
      final first = decode(grantValue());
      expect(
        first.scope.authorityRevision,
        'v1.9ebf1713810fb759bb0c17ca59f1dcb887c4d118d1f1521d3fd62ae4077e42e5',
      );
      expect(
        first.fence,
        decode(Map.fromEntries(grantValue().entries.toList().reversed)).fence,
      );
      expect(first.fence, isNot(decode(grantValue(revision: 2)).fence));
      for (final value in [
        grantValue()..['subject'] = sid,
        grantValue()..['extra'] = true,
        grantValue()..['schemaVersion'] = 1.0,
        grantValue()..['membershipRevision'] = 1.0,
        grantValue()..['active'] = false,
        grantValue()..['conversationRevision'] = 9007199254740992,
      ]) {
        expect(() => decode(value), throwsA(isA<AuthenticatedChatFailure>()));
      }
    },
  );

  group('real disk, auth lifecycle, existing outbox executor', () {
    late Directory root;
    late AuthenticatedChatStore store;
    late Backend backend;
    late Api api;
    final controllers = <AuthenticatedChatController>[];
    AuthenticatedChatController create() {
      final controller = AuthenticatedChatController(
        backend: backend,
        store: store,
        apiFactory: (_) => api,
      );
      controllers.add(controller);
      return controller;
    }

    setUp(() async {
      controllers.clear();
      root = await Directory.systemTemp.createTemp('authenticated-chat-test-');
      store = AuthenticatedChatStore(root, conversationId: () => conversation);
      backend = Backend();
      api = Api();
    });
    tearDown(() async {
      for (final controller in controllers) {
        await controller.closePreservingData();
      }
      await backend.events.close();
      await root.delete(recursive: true);
    });

    test('RPC timeout retries the persisted conversation UUID', () async {
      backend.failure = TimeoutException('synthetic');
      final controller = create();
      await controller.refresh();
      expect(controller.resources, isNull);
      backend.failure = null;
      await controller.refresh();
      expect(backend.openedIds, [conversation, conversation]);
      expect(controller.state, LocalChatSessionState.active);
      expect(api.sends, 0);
    });

    test(
      'provider mismatch pauses until a manual retry restores chat',
      () async {
        api.lookupFailure = const ProductionChatFailure(
          productionModelProviderMismatch,
        );
        final controller = create();
        await controller.refresh();
        final runtime = controller.resources!;
        await runtime.reconnect();
        expect(
          runtime.connection.state.phase,
          ChatConnectionPhase.modelProviderMismatch,
        );
        expect(runtime.connection.state.rpcAvailable, isFalse);
        runtime.composer.updateDraft('합성 질문');
        await runtime.composer.submit();
        final probes = api.lookups;
        await runtime.wake();
        expect(api.lookups, probes);
        expect(api.sends, 0);

        api.lookupFailure = null;
        await runtime.connection.retry();
        expect(runtime.connection.state.phase, ChatConnectionPhase.connected);
        expect(api.sends, 1);
      },
    );

    test(
      'authenticated composer rejects oversized text before creating a request',
      () async {
        final controller = create();
        await controller.refresh();
        final resources = controller.resources!;
        final exact = '${'가' * 1364}\n나';
        resources.composer.updateDraft('${exact}x');
        expect(resources.composer.isDraftOverByteLimit, isTrue);
        await resources.composer.submit();
        expect(await resources.database.outboxDao.getAll(), isEmpty);
        expect(api.sends, 0);

        resources.composer.updateDraft(exact);
        expect(resources.composer.canSubmit, isTrue);
        await resources.composer.submit();
        expect(
          (await resources.database.messageDao.getAll()).single.bodyText,
          exact,
        );
      },
    );

    test(
      'background admission waits for foreground authority revalidation',
      () async {
        final controller = create();
        controller.setForeground(false);
        await controller.refresh();
        expect(api.lookups, 0);
        final old = controller.resources!;
        backend.revision = 2;
        controller.setForeground(true);
        await controller.refresh();
        expect(old.usable, isFalse);
        expect(
          controller.resources!.grant.scope.authorityRevision,
          isNot(old.grant.scope.authorityRevision),
        );
        expect(api.lookups, greaterThan(0));
        expect(api.sends, 0);
      },
    );

    test(
      'grounding rechecks on return while outbox admission is pending',
      () async {
        final controller = create();
        await controller.refresh();
        final runtime = controller.resources!;
        final before = api.lookups;
        const result = GroundedChatResult('합성 근무표');
        api.groundingResult = Future.value(result);

        controller.setForeground(false);
        expect(await runtime.openGrounding(assistant, assistant), isNull);
        expect(api.groundingReads, 0);

        final admission = Completer<void>();
        backend.opening = admission;
        try {
          controller.setForeground(true);
          expect(
            await runtime.openGrounding(assistant, assistant),
            same(result),
          );
          expect(api.groundingReads, 1);
          expect(
            runtime.connection.state.phase,
            ChatConnectionPhase.background,
          );
          expect(api.lookups, before);

          final lateResult = Completer<GroundedChatResult?>();
          api.groundingResult = lateResult.future;
          final reading = runtime.openGrounding(assistant, assistant);
          backend.failure = const AuthenticatedChatFailure(
            'chat_authority_invalid',
          );
          admission.complete();
          await controller.refresh();
          expect(runtime.usable, isFalse);
          lateResult.complete(result);
          expect(await reading, isNull);
          expect(api.sends, 0);
        } finally {
          if (!admission.isCompleted) admission.complete();
        }
      },
    );

    test(
      'reply survives normal close and disk reopen without another dispatch',
      () async {
        final controller = create();
        await controller.refresh();
        final runtime = controller.resources!;
        runtime.composer.updateDraft('합성 질문');
        await runtime.composer.submit();
        await runtime.wake();
        final before = await runtime.database
            .select(runtime.database.localMessages)
            .get();
        expect(before, hasLength(2));
        expect(api.sends, 1);
        final request = before.singleWhere((row) => row.senderKind == 'user');
        expect(request.localId, request.clientMessageId);
        expect(request.serverId, request.localId);
        final assistantRow = before.singleWhere(
          (row) => row.senderKind == 'system',
        );
        expect(assistantRow.localId, 'production-assistant:$assistant');
        await controller.closePreservingData();
        controllers.remove(controller);
        final reopened = create();
        await reopened.refresh();
        final db = reopened.resources!.database;
        final after = await db.select(db.localMessages).get();
        expect(
          after.map((row) => row.localId).toSet(),
          before.map((row) => row.localId).toSet(),
        );
        expect((await db.outboxDao.getAll()).single.state, 'completed');
        expect(api.sends, 1);
      },
    );

    test(
      'lost send receipt is recovered by the original ID after restart',
      () async {
        api.loseReceipt = true;
        final controller = create();
        await controller.refresh();
        final runtime = controller.resources!;
        runtime.composer.updateDraft('합성 질문');
        await runtime.composer.submit();
        await runtime.wake();
        final pending = (await runtime.database.outboxDao.getAll()).single;
        expect(pending.lastErrorCode, 'production_outcome_unknown');
        await controller.closePreservingData();
        controllers.remove(controller);
        final reopened = create();
        await reopened.refresh();
        final db = reopened.resources!.database;
        // The normal deferred delay is intentional; make this offline fixture due.
        await db.customStatement(
          'UPDATE outbox_commands SET next_attempt_at = 0',
        );
        await reopened.resources!.wake();
        expect((await db.outboxDao.getAll()).single.id, pending.id);
        expect((await db.outboxDao.getAll()).single.state, 'completed');
        expect(await db.select(db.localMessages).get(), hasLength(2));
        expect(api.sends, 1);
      },
    );

    test(
      'explicit logout immediately fences and then purges owned data',
      () async {
        final controller = create();
        controller.start();
        await controller.refresh().timeout(const Duration(seconds: 8));
        final runtime = controller.resources!;
        final signingOut = controller.signOut();
        expect(runtime.usable, isFalse);
        expect(controller.state, isNot(LocalChatSessionState.active));
        await signingOut.timeout(const Duration(seconds: 8));
        expect(await store.account(identity).exists(), isFalse);
        expect(controller.resources, isNull);
      },
    );

    test(
      'a late authority response after auth loss cannot admit a database',
      () async {
        final controller = create();
        controller.start();
        backend.opening = Completer<void>();
        final refreshing = controller.refresh();
        while (backend.openedIds.isEmpty) {
          await Future<void>.delayed(Duration.zero);
        }
        backend.identityValue = null;
        backend.events.add(null);
        backend.opening!.complete();
        await refreshing;
        await controller.refresh();
        expect(controller.resources, isNull);
        expect(controller.state, isNot(LocalChatSessionState.active));
        expect(api.sends, 0);
      },
    );

    test(
      'grant rotation uses a new namespace and removes the previous one',
      () async {
        final controller = create();
        await controller.refresh();
        final old = controller.resources!;
        backend.revision = 2;
        await controller.refresh();
        expect(old.usable, isFalse);
        expect(controller.resources!.directory.path, isNot(old.directory.path));
        expect(await old.directory.exists(), isFalse);
        expect(api.sends, 0);
      },
    );

    test('authority rejection fences and purges the old namespace', () async {
      final controller = create();
      await controller.refresh();
      final old = controller.resources!;
      backend.failure = const AuthenticatedChatFailure(
        'chat_authority_invalid',
      );
      await controller.refresh();
      expect(old.usable, isFalse);
      expect(await old.directory.exists(), isFalse);
      expect(controller.resources, isNull);
    });
  });
}
