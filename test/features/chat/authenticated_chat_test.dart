import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timefit_native/app/theme/app_theme.dart';
import 'package:timefit_native/features/chat/application/chat_connection_controller.dart';
import 'package:timefit_native/features/chat/application/chat_session_coordinator.dart';
import 'package:timefit_native/features/chat/authenticated/authenticated_account_entry.dart';
import 'package:timefit_native/features/chat/authenticated/authenticated_chat_app.dart';
import 'package:timefit_native/features/chat/authenticated/authenticated_chat_backend.dart';
import 'package:timefit_native/features/chat/authenticated/authenticated_chat_controller.dart';
import 'package:timefit_native/features/chat/authenticated/authenticated_chat_store.dart';
import 'package:timefit_native/features/chat/domain/schedule_preview.dart';
import 'package:timefit_native/features/chat/infrastructure/production_chat_transport.dart';
import 'package:timefit_native/src/app_environment.dart';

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
  final events = StreamController<ChatAuthChange>.broadcast(sync: true);
  Object? failure;
  Object? signInFailure;
  Object? verificationFailure;
  Completer<void>? signingIn;
  Completer<void>? verifying;
  bool emitSignedIn = true;
  int signInCalls = 0;
  int signedInVerifications = 0;
  Completer<void>? opening;
  void Function()? onOpen;
  int revision = 1;
  final openedIds = <String>[];
  List<ChatOrganization> memberships = [organization];
  ChatAccountSetup? setup;
  ChatRegistration? registration;
  int registrationCalls = 0;
  final acceptedInvitations = <String>[];
  @override
  String? get currentBinding => identityValue?.binding;
  @override
  Stream<ChatAuthChange> get changes => events.stream;
  @override
  Future<ChatAuthIdentity?> verifyIdentity() async {
    if (identityValue != null) signedInVerifications++;
    await verifying?.future;
    if (verificationFailure case final error?) throw error;
    return identityValue;
  }

  @override
  Future<void> signIn(String email, String password) async {
    signInCalls++;
    await signingIn?.future;
    if (signInFailure case final error?) throw error;
    identityValue = identity;
    if (emitSignedIn) events.add(ChatAuthChange.sessionNotification);
  }

  @override
  Future<void> register(ChatRegistration value) async {
    registrationCalls++;
    registration = value;
  }

  @override
  Future<ChatAccountSetup?> accountSetup(ChatAuthIdentity identity) async =>
      setup;

  @override
  Future<void> acceptInvitation(
    ChatAuthIdentity identity,
    String invitationId,
  ) async {
    acceptedInvitations.add(invitationId);
    memberships = [organization];
  }

  @override
  Future<void> signOut() async {
    identityValue = null;
    events.add(ChatAuthChange.sessionNotification);
  }

  @override
  Future<String?> accessToken(ChatAuthIdentity identity) async => null;
  @override
  Future<List<ChatOrganization>> organizations(
    ChatAuthIdentity identity,
  ) async => memberships;
  @override
  Future<VerifiedChatGrant> openConversation(
    ChatAuthIdentity identity,
    ChatOrganization organization,
    String conversationId,
  ) async {
    openedIds.add(conversationId);
    onOpen?.call();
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
  test(
    'registration uses the existing TimeFit edge function and role fields',
    () async {
      final bodies = <Object?>[];
      final client = SupabaseClient(
        'https://session.example.test',
        'fixture-public-key',
        httpClient: MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/functions/v1/register-user');
          bodies.add(jsonDecode(request.body));
          return http.Response(
            jsonEncode({'userId': subject}),
            201,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      final backend = SupabaseAuthenticatedChatBackend(client);
      for (final role in ChatAccountRole.values) {
        await backend.register(
          ChatRegistration(
            email: ' Test@Example.test ',
            password: ' fixture-pass ',
            displayName: ' 검수 계정 ',
            role: role,
            organizationName: ' 검수 매장 ',
          ),
        );
      }
      expect(bodies, [
        for (final role in ChatAccountRole.values)
          {
            'email': 'test@example.test',
            'password': ' fixture-pass ',
            'displayName': '검수 계정',
            'accountType': role.name,
            'organizationName': role == ChatAccountRole.manager
                ? '검수 매장'
                : null,
          },
      ]);
      expect(backend.currentBinding, isNull);
    },
  );

  test(
    'duplicate registration remains a single request with a safe error',
    () async {
      var requests = 0;
      final client = SupabaseClient(
        'https://session.example.test',
        'fixture-public-key',
        httpClient: MockClient((request) async {
          requests++;
          expect(request.url.path, '/functions/v1/register-user');
          return http.Response(
            '{"error":"A user with this email address has already been registered"}',
            409,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      await expectLater(
        SupabaseAuthenticatedChatBackend(client).register(
          const ChatRegistration(
            email: 'test@example.test',
            password: 'fixture-pass',
            displayName: '검수 계정',
            role: ChatAccountRole.employee,
          ),
        ),
        throwsA(
          isA<AuthenticatedChatFailure>().having(
            (error) => error.code,
            'code',
            'account_exists',
          ),
        ),
      );
      expect(requests, 1);
    },
  );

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

  test('staging binds to the configured auth and schedule origins', () {
    AuthenticatedChatConfiguration configure({
      AppEnvironment environment = AppEnvironment.staging,
      String auth = 'https://auth.qa.example.test',
      String chat = 'https://ax.qa.example.test',
      String? web,
      bool localQa = false,
      bool directory = false,
      bool useProductionAuthForStaging = false,
      bool stagingChatOnly = false,
      ProductionChatModelProvider provider =
          ProductionChatModelProvider.openAiApi,
    }) => AuthenticatedChatConfiguration(
      environment: environment,
      supabaseOrigin: Uri.parse(auth),
      chatOrigin: Uri.parse(chat),
      publishableKey: 'sb_publishable_synthetic_public_fixture',
      localQa: localQa,
      useDirectory: directory,
      useProductionAuthForStaging: useProductionAuthForStaging,
      stagingChatOnly: stagingChatOnly,
      modelProvider: provider,
      scheduleWebOrigin: web == null ? null : Uri.parse(web),
    );

    const stagingWeb = 'https://schedule.qa.example.test';
    final approved = configure(web: stagingWeb);
    expect(approved.scheduleWebOrigin, Uri.parse(stagingWeb));
    expect(
      approved.isolatedStorageNamespace,
      configure().isolatedStorageNamespace,
    );
    expect(
      approved.isolatedStorageNamespace,
      isNot(
        configure(
          chat: 'https://next-ax.qa.example.test',
        ).isolatedStorageNamespace,
      ),
    );
    expect(
      approved.isolatedStorageNamespace,
      isNot(
        configure(
          auth: 'https://next-auth.qa.example.test',
        ).isolatedStorageNamespace,
      ),
    );
    const productionAuth = 'https://xzcvgxnhospcedeebnsf.supabase.co';
    final sharedAuth = configure(
      auth: productionAuth,
      web: stagingWeb,
      useProductionAuthForStaging: true,
    );
    expect(sharedAuth.supabaseOrigin, Uri.parse(productionAuth));
    expect(sharedAuth.isolatedStorageNamespace, isNotNull);
    expect(
      sharedAuth.isolatedStorageNamespace,
      isNot(approved.isolatedStorageNamespace),
    );
    const productionWeb = 'https://timefit-omega.vercel.app';
    expect(
      configure(
        auth: productionAuth,
        web: productionWeb,
        useProductionAuthForStaging: true,
      ).scheduleWebOrigin,
      Uri.parse(productionWeb),
    );
    expect(
      configure(
        auth: productionAuth,
        useProductionAuthForStaging: true,
        stagingChatOnly: true,
      ).stagingChatOnly,
      isTrue,
    );

    for (final rejected in [
      () => configure(auth: productionAuth),
      () => configure(useProductionAuthForStaging: true),
      () => configure(web: stagingWeb, stagingChatOnly: true),
      () => configure(
        auth: productionAuth,
        web: productionWeb,
        useProductionAuthForStaging: true,
        stagingChatOnly: true,
      ),
      () => configure(
        auth: productionAuth,
        web: '$productionWeb/path',
        useProductionAuthForStaging: true,
      ),
      () => configure(
        auth: productionAuth,
        directory: true,
        useProductionAuthForStaging: true,
      ),
      () => configure(
        environment: AppEnvironment.dev,
        auth: productionAuth,
        useProductionAuthForStaging: true,
      ),
      () => configure(chat: 'https://timefit-omega.vercel.app'),
      () => configure(web: 'https://timefit-omega.vercel.app'),
      () => configure(web: 'https://username@schedule.qa.example.test'),
      () => configure(chat: 'https://ax.qa.example.test/v1'),
      () => configure(chat: 'https://ax.qa.example.test:8443'),
      () => configure(chat: 'https://127.0.0.1'),
      () => configure(auth: 'http://auth.qa.example.test'),
      () => configure(directory: true),
      () => configure(
        localQa: true,
        auth: 'https://127.0.0.1:8443',
        chat: 'https://127.0.0.1:8444',
      ),
      () => configure(provider: ProductionChatModelProvider.delegatedSdk),
      () => configure(environment: AppEnvironment.production),
    ]) {
      expect(rejected, throwsFormatException);
    }
  });

  test(
    'production chat requires a fixed public origin and production Auth',
    () {
      AuthenticatedChatConfiguration production({
        String auth = 'https://xzcvgxnhospcedeebnsf.supabase.co',
        String chat = 'https://ax.release.example.test',
        bool useDirectory = false,
        bool useProductionAuthForStaging = false,
      }) => AuthenticatedChatConfiguration(
        environment: AppEnvironment.production,
        supabaseOrigin: Uri.parse(auth),
        publishableKey: 'sb_publishable_synthetic_public_fixture',
        chatOrigin: Uri.parse(chat),
        useDirectory: useDirectory,
        useProductionAuthForStaging: useProductionAuthForStaging,
      );

      expect(production().isolatedStorageNamespace, isNull);
      const macMini = 'https://macmini.tailc4937a.ts.net:8443';
      expect(production(chat: macMini).chatOrigin.port, 8443);
      for (final rejected in [
        () => production(auth: 'https://auth.qa.example.test'),
        () => production(chat: 'https://timefit-ax-qa.tailc4937a.ts.net'),
        () => production(chat: 'https://macmini.tailc4937a.ts.net'),
        () => production(chat: 'https://macmini.tailc4937a.ts.net:10000'),
        () => production(chat: '$macMini/v1'),
        () => production(chat: macMini, useDirectory: true),
        () => production(chat: 'https://timefit-omega.vercel.app'),
        () => production(chat: 'https://127.0.0.1'),
        () => production(chat: 'https://timefit-ax.internal'),
        () => production(chat: 'https://ax.release.example.test/v1'),
        () => production(useDirectory: true),
        () => production(useProductionAuthForStaging: true),
      ]) {
        expect(rejected, throwsFormatException);
      }
    },
  );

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

  testWidgets('signup validates fields and returns to login with the email', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final backend = Backend()..identityValue = null;
    final controller = AuthenticatedChatController(
      backend: backend,
      store: AuthenticatedChatStore(Directory.systemTemp),
      apiFactory: (_) => Api(),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: AuthenticatedAccountEntry(controller: controller),
      ),
    );
    final submit = find.byKey(const ValueKey('ax-account-submit'));
    final email = find.byKey(const ValueKey('ax-account-email'));
    final password = find.byKey(const ValueKey('ax-account-password'));
    await tester.tap(find.text('새 계정 만들기'));
    await tester.pump(const Duration(milliseconds: 360));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump(const Duration(milliseconds: 360));
    expect(find.text('이메일 주소를 입력해 주세요.'), findsOneWidget);
    expect(backend.registrationCalls, 0);
    await tester.enterText(email, 'fixture@example.test');
    await tester.enterText(
      find.byKey(const ValueKey('ax-account-name')),
      '검수 계정',
    );
    await tester.enterText(password, 'fixture-pass');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump(const Duration(milliseconds: 360));
    expect(backend.registrationCalls, 1);
    expect(backend.registration?.role, ChatAccountRole.employee);
    expect(find.text('가입이 완료됐습니다. 같은 이메일로 로그인해 주세요.'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(email).controller!.text,
      'fixture@example.test',
    );
    expect(tester.widget<TextFormField>(password).controller!.text, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    unawaited(backend.events.close());
  });

  test('production consent gates chat before opening an outbox', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final root = await Directory.systemTemp.createTemp('ax-model-consent-');
    final backend = Backend();
    final api = Api();
    final controller = AuthenticatedChatController(
      backend: backend,
      store: AuthenticatedChatStore(root),
      apiFactory: (_) => api,
      modelConsentPreferences: preferences,
    );
    addTearDown(() async {
      await controller.closePreservingData();
      await backend.events.close();
      await root.delete(recursive: true);
    });

    await controller.refresh();
    expect(controller.hasVerifiedIdentity, isTrue);
    expect(controller.needsModelConsent, isTrue);
    expect(backend.openedIds, isEmpty);
    expect(controller.resources, isNull);

    AccountEntryProgress? progressWhenOpening;
    bool? consentVisibleWhenOpening;
    backend.onOpen = () {
      progressWhenOpening = controller.entryProgress;
      consentVisibleWhenOpening = controller.needsModelConsent;
    };
    final entering = controller.allowModelSharing();
    expect(controller.entryProgress, AccountEntryProgress.enteringWorkspace);
    await controller.allowModelSharing();
    await entering;
    expect(progressWhenOpening, AccountEntryProgress.enteringWorkspace);
    expect(consentVisibleWhenOpening, isFalse);
    expect(controller.entryProgress, isNull);
    expect(controller.needsModelConsent, isFalse);
    expect(backend.openedIds, hasLength(1));
    expect(controller.resources?.usable, isTrue);
    expect(preferences.getKeys(), hasLength(1));

    await controller.refresh();
    expect(controller.needsModelConsent, isFalse);
    expect(api.sends, 0);
  });

  group('account entry transition', () {
    late Directory root;
    late Backend backend;
    late AuthenticatedChatController controller;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('ax-account-entry-');
      backend = Backend()..identityValue = null;
    });

    AuthenticatedChatController createController() =>
        controller = AuthenticatedChatController(
          backend: backend,
          store: AuthenticatedChatStore(
            root,
            conversationId: () => conversation,
          ),
          apiFactory: (_) => Api(),
        );

    tearDown(() async {
      await backend.events.close();
      await root.delete(recursive: true);
    });

    Future<void> waitFor(bool Function() ready) async {
      for (var attempt = 0; attempt < 200; attempt++) {
        if (ready()) return;
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      fail('Account entry did not reach the expected state.');
    }

    test(
      'a background auth error cannot cancel a successful sign-in',
      () async {
        createController().start();
        await controller.refresh();
        final verifying = Completer<void>();
        backend.verifying = verifying;
        final transitions = <AccountEntryProgress?>[];
        controller.addListener(() {
          if (transitions.isEmpty ||
              transitions.last != controller.entryProgress) {
            transitions.add(controller.entryProgress);
          }
        });
        final operation = controller.signIn(
          'fixture@example.test',
          'fixture-pass',
        );
        try {
          await waitFor(() => backend.signedInVerifications == 1);
          expect(
            controller.entryProgress,
            AccountEntryProgress.preparingWorkspace,
          );
          backend.events.addError(
            StateError('synthetic background refresh error'),
          );
          expect(controller.errorCode, isNull);
          verifying.complete();
          expect(await operation, isNull);
          expect(transitions, [
            AccountEntryProgress.signingIn,
            AccountEntryProgress.preparingWorkspace,
            null,
          ]);
          expect(controller.resources?.usable, isTrue);
          expect(backend.openedIds, [conversation]);
          expect(backend.signInCalls, 1);
        } finally {
          if (!verifying.isCompleted) verifying.complete();
          await operation;
          await controller.closePreservingData();
        }
      },
    );

    test(
      'settled sign-in ignores a repeated notification for the same session',
      () async {
        createController().start();
        try {
          await controller.signIn('fixture@example.test', 'fixture-pass');
          final admitted = controller.resources;
          expect(admitted?.usable, isTrue);
          backend.events.add(ChatAuthChange.sessionNotification);
          backend.events.add(ChatAuthChange.sessionNotification);
          // An explicit operation drains prior work on the controller queue.
          await controller.register(
            const ChatRegistration(
              email: 'fixture@example.test',
              password: 'fixture-pass',
              displayName: '검수 계정',
              role: ChatAccountRole.employee,
            ),
          );
          expect(controller.resources, same(admitted));
          expect(backend.openedIds, [conversation]);
          expect(backend.signInCalls, 1);

          backend.revision++;
          backend.events.add(ChatAuthChange.revalidate);
          await waitFor(
            () =>
                controller.resources?.usable == true &&
                controller.resources != admitted,
          );
          expect(backend.openedIds, [conversation, conversation]);
        } finally {
          await controller.closePreservingData();
        }
      },
    );

    test(
      'a corrected retry stays in workspace preparation through a late auth event',
      () async {
        createController().start();
        await controller.refresh();
        backend.signInFailure = const AuthenticatedChatFailure(
          'invalid_credentials',
        );
        await controller.signIn(
          'fixture@example.test',
          'incorrect-fixture-pass',
        );
        expect(controller.errorCode, 'invalid_credentials');
        expect(controller.entryProgress, isNull);
        final opening = Completer<void>();
        final verifying = Completer<void>();
        final signingIn = Completer<void>();
        backend
          ..signInFailure = null
          ..opening = opening
          ..emitSignedIn = false
          ..signingIn = signingIn;
        final operation = controller.signIn(
          'fixture@example.test',
          'fixture-pass',
        );
        try {
          expect(controller.entryProgress, AccountEntryProgress.signingIn);
          await controller.signIn('fixture@example.test', 'fixture-pass');
          await waitFor(() => backend.signInCalls == 2);
          backend.verifying = verifying;
          signingIn.complete();
          await waitFor(() => backend.signedInVerifications == 1);
          expect(
            controller.entryProgress,
            AccountEntryProgress.preparingWorkspace,
          );
          backend.events.add(ChatAuthChange.sessionNotification);
          verifying.complete();
          await waitFor(() => backend.openedIds.isNotEmpty);
          expect(
            controller.entryProgress,
            AccountEntryProgress.preparingWorkspace,
          );
          expect(controller.errorCode, isNull);
          opening.complete();
          await operation;
          expect(controller.entryProgress, isNull);
          expect(controller.resources?.usable, isTrue);
          expect(backend.openedIds, [conversation]);
          expect(backend.signedInVerifications, 1);
        } finally {
          for (final gate in [opening, verifying, signingIn]) {
            if (!gate.isCompleted) gate.complete();
          }
          await operation;
          await controller.closePreservingData();
        }
      },
    );

    testWidgets(
      'the login error appears only after rejection and can be retried',
      (tester) async {
        final first = Completer<void>();
        final second = Completer<void>();
        backend
          ..signingIn = first
          ..signInFailure = const AuthenticatedChatFailure(
            'invalid_credentials',
          );
        final submit = find.byKey(const ValueKey('ax-account-submit'));
        final email = find.byKey(const ValueKey('ax-account-email'));
        final password = find.byKey(const ValueKey('ax-account-password'));
        final error = find.text('이메일 또는 비밀번호를 다시 확인해 주세요.');
        await tester.pumpWidget(
          AuthenticatedChatApp(controller: createController()),
        );
        await tester.pumpAndSettle();
        try {
          await tester.enterText(email, 'fixture@example.test');
          await tester.enterText(password, 'fixture-pass');
          await tester.ensureVisible(submit);
          final repeat = tester.widget<FilledButton>(submit).onPressed!;
          await tester.tap(submit);
          repeat();
          await tester.pump();
          expect(find.text('로그인 중'), findsOneWidget);
          expect(tester.widget<FilledButton>(submit).onPressed, isNull);
          expect(error, findsNothing);
          expect(backend.signInCalls, 1);

          first.complete();
          await tester.pumpAndSettle();
          expect(error, findsOneWidget);
          expect(
            tester.widget<TextFormField>(email).controller!.text,
            'fixture@example.test',
          );
          expect(backend.openedIds, isEmpty);

          backend.signingIn = second;
          await tester.enterText(password, 'second-fixture-pass');
          await tester.ensureVisible(submit);
          await tester.tap(submit);
          await tester.pump();
          expect(find.text('로그인 중'), findsOneWidget);
          expect(error, findsNothing);
          expect(backend.signInCalls, 2);
          second.complete();
          await tester.pumpAndSettle();
          expect(error, findsOneWidget);
        } finally {
          if (!first.isCompleted) first.complete();
          if (!second.isCompleted) second.complete();
          await tester.pump();
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        }
      },
    );

    test(
      'a saved session restores through the same workspace without signing in',
      () async {
        backend.identityValue = identity;
        final another = ChatOrganization(
          id: '99999999-9999-4999-8999-999999999999',
          name: '다른 합성 조직',
        );
        backend.memberships = [another, organization];
        const savedConversation = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
        final saved = AuthenticatedChatStore(
          root,
          conversationId: () => savedConversation,
        );
        await saved.selectOrganization(identity, organization.id);
        await saved.conversation(identity, organization.id);
        final verifying = Completer<void>();
        backend.verifying = verifying;
        createController().start();
        try {
          expect(
            controller.entryProgress,
            AccountEntryProgress.restoringSession,
          );
          backend.events.add(ChatAuthChange.sessionNotification);
          verifying.complete();
          await waitFor(() => controller.entryProgress == null);
          expect(controller.resources?.usable, isTrue);
          expect(controller.organization, same(organization));
          expect(backend.signInCalls, 0);
          expect(backend.openedIds, [savedConversation]);
        } finally {
          if (!verifying.isCompleted) verifying.complete();
          await controller.closePreservingData();
        }
      },
    );

    test(
      'several memberships wait for a selection before opening chat',
      () async {
        backend.memberships = [
          ChatOrganization(
            id: '99999999-9999-4999-8999-999999999999',
            name: '다른 합성 조직',
          ),
          organization,
        ];
        createController().start();
        try {
          expect(
            await controller.signIn('fixture@example.test', 'fixture-pass'),
            isNull,
          );
          expect(controller.hasVerifiedIdentity, isTrue);
          expect(controller.entryProgress, isNull);
          expect(controller.organizations, backend.memberships);
          expect(backend.openedIds, isEmpty);
          await controller.selectOrganization(organization);
          expect(controller.resources?.usable, isTrue);
          expect(backend.openedIds, [conversation]);
        } finally {
          await controller.closePreservingData();
        }
      },
    );

    testWidgets(
      'an invalid stored session returns to sign-in with an explanation',
      (tester) async {
        backend
          ..identityValue = identity
          ..verificationFailure = const AuthenticatedChatFailure(
            'auth_required',
          );
        await tester.pumpWidget(
          AuthenticatedChatApp(controller: createController()),
        );
        await tester.pumpAndSettle();
        expect(find.text('저장된 로그인 세션이 끝났습니다. 다시 로그인해 주세요.'), findsOneWidget);
        expect(find.text('세션 다시 확인'), findsNothing);
        expect(backend.signInCalls, 0);
        expect(backend.openedIds, isEmpty);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets('a failed restore offers retry without sending credentials', (
      tester,
    ) async {
      backend
        ..identityValue = identity
        ..verificationFailure = TimeoutException(
          'synthetic connection failure',
        );
      final retry = find.text('세션 다시 확인');
      await tester.pumpWidget(
        AuthenticatedChatApp(controller: createController()),
      );
      await tester.pumpAndSettle();
      expect(retry, findsOneWidget);
      expect(backend.signedInVerifications, 1);
      final verifying = Completer<void>();
      backend.verifying = verifying;
      try {
        await tester.ensureVisible(retry);
        await tester.tap(retry);
        await tester.pump();
        expect(find.text('로그인 세션 복원 중'), findsOneWidget);
        expect(find.textContaining('세션을 확인하지 못했습니다'), findsNothing);
        verifying.complete();
        await tester.pumpAndSettle();
        expect(retry, findsOneWidget);
        expect(backend.signedInVerifications, 2);
        expect(backend.signInCalls, 0);
      } finally {
        if (!verifying.isCompleted) verifying.complete();
        await tester.pump();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });
  });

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

    test(
      'signup alone grants no chat access and an invite requires acceptance',
      () async {
        backend.identityValue = null;
        backend.memberships = [];
        backend.setup = ChatAccountSetup(
          role: ChatAccountRole.employee,
          employeeCode: 'FIXTURE1',
          invite: ChatInvitation(id: sid, organizationName: organization.name),
        );
        final controller = create();
        const registration = ChatRegistration(
          email: 'test@example.test',
          password: 'fixture-pass',
          displayName: '검수 계정',
          role: ChatAccountRole.employee,
        );
        expect(await controller.register(registration), isTrue);
        expect(controller.hasVerifiedIdentity, isFalse);
        expect(backend.openedIds, isEmpty);
        await controller.signIn(registration.email, registration.password);
        expect(controller.hasVerifiedIdentity, isTrue);
        expect(controller.errorCode, 'no_active_membership');
        expect(controller.accountSetup?.invite?.id, sid);
        expect(backend.openedIds, isEmpty);
        await controller.acceptInvitation();
        await controller.acceptInvitation();
        expect(backend.acceptedInvitations, [sid]);
        expect(backend.openedIds, [conversation]);
        expect(controller.state, LocalChatSessionState.active);
        expect(controller.accountSetup, isNull);
      },
    );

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
        backend.events.add(ChatAuthChange.sessionNotification);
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
