import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../src/app_environment.dart';
import '../domain/https_origin.dart';
import '../domain/schedule_preview.dart';
import '../infrastructure/production_chat_transport.dart';

const _productionAuthHost = 'xzcvgxnhospcedeebnsf.supabase.co';
const _macMiniProductionChatOrigin = 'https://macmini.tailc4937a.ts.net:8443';
const _timeFitQaChatHosts = {
  'macmini.tailc4937a.ts.net',
  'timefit-ax-qa.tailc4937a.ts.net',
};

final class AuthenticatedChatConfiguration {
  AuthenticatedChatConfiguration({
    required this.supabaseOrigin,
    required this.publishableKey,
    required this.chatOrigin,
    this.environment = AppEnvironment.dev,
    this.useDirectory = false,
    this.localQa = false,
    this.useProductionAuthForStaging = false,
    this.stagingAxCa = '',
    this.stagingChatOnly = false,
    this.modelProvider = ProductionChatModelProvider.openAiApi,
    this.scheduleWebOrigin,
  }) {
    if (!publishableKey.startsWith('sb_publishable_') ||
        publishableKey.length < 30 ||
        publishableKey.length > 512 ||
        publishableKey.contains(RegExp(r'\s'))) {
      throw const FormatException('authenticated_chat_configuration_invalid');
    }
    if ((useProductionAuthForStaging ||
            stagingAxCa.isNotEmpty ||
            stagingChatOnly) &&
        environment != AppEnvironment.staging) {
      throw const FormatException('authenticated_chat_staging_invalid');
    }
    if (localQa) {
      if (environment != AppEnvironment.dev ||
          !kDebugMode ||
          useDirectory ||
          scheduleWebOrigin != null ||
          !isLocalChatOrigin(supabaseOrigin) ||
          !isLocalChatOrigin(chatOrigin)) {
        throw const FormatException('authenticated_chat_local_qa_invalid');
      }
      return;
    }
    if (environment == AppEnvironment.staging) {
      final validAuthOrigin = useProductionAuthForStaging
          ? supabaseOrigin.toString() == 'https://$_productionAuthHost'
          : _isStagingOrigin(supabaseOrigin);
      final webOrigin = scheduleWebOrigin;
      final validWebOrigin =
          webOrigin == null ||
          _isStagingOrigin(webOrigin) ||
          (useProductionAuthForStaging &&
              webOrigin.toString() == 'https://$timeFitProductionWebHost');
      if (useDirectory ||
          (stagingChatOnly && webOrigin != null) ||
          modelProvider != ProductionChatModelProvider.openAiApi ||
          !validAuthOrigin ||
          !_isStagingOrigin(chatOrigin) ||
          !validWebOrigin) {
        throw const FormatException('authenticated_chat_staging_invalid');
      }
      return;
    }
    final macMiniProduction =
        environment == AppEnvironment.production &&
        chatOrigin.toString() == _macMiniProductionChatOrigin;
    if (environment == AppEnvironment.production &&
        !macMiniProduction &&
        (!isNamedHttpsOrigin(chatOrigin) ||
            chatOrigin.host == _productionAuthHost ||
            chatOrigin.host == timeFitProductionWebHost ||
            chatOrigin.host.endsWith('.internal') ||
            chatOrigin.host.endsWith('.local') ||
            _timeFitQaChatHosts.contains(chatOrigin.host))) {
      throw const FormatException('authenticated_chat_configuration_invalid');
    }
    if (scheduleWebOrigin != null ||
        (environment == AppEnvironment.production && useDirectory) ||
        modelProvider != ProductionChatModelProvider.openAiApi ||
        supabaseOrigin.toString() != 'https://$_productionAuthHost' ||
        chatOrigin.scheme != 'https' ||
        chatOrigin.host.isEmpty ||
        chatOrigin.userInfo.isNotEmpty ||
        chatOrigin.path.isNotEmpty ||
        chatOrigin.hasQuery ||
        chatOrigin.hasFragment ||
        (chatOrigin.hasPort && !macMiniProduction)) {
      throw const FormatException('authenticated_chat_configuration_invalid');
    }
  }

  factory AuthenticatedChatConfiguration.fromEnvironment(
    AppEnvironment environment,
  ) {
    const webOrigin = String.fromEnvironment('TIMEFIT_AX_SAAS_ORIGIN');
    return AuthenticatedChatConfiguration(
      environment: environment,
      supabaseOrigin: Uri.parse(
        const String.fromEnvironment('TIMEFIT_SUPABASE_URL'),
      ),
      publishableKey: const String.fromEnvironment(
        'TIMEFIT_SUPABASE_PUBLISHABLE_KEY',
      ),
      chatOrigin: Uri.parse(
        const String.fromEnvironment('TIMEFIT_AX_CHAT_ORIGIN'),
      ),
      useDirectory: const bool.fromEnvironment('TIMEFIT_AX_USE_DIRECTORY'),
      localQa: const bool.fromEnvironment('TIMEFIT_AX_LOCAL_QA'),
      useProductionAuthForStaging: const bool.fromEnvironment(
        'TIMEFIT_AX_STAGING_USE_PRODUCTION_AUTH',
      ),
      stagingAxCa: const String.fromEnvironment('TIMEFIT_AX_STAGING_AX_CA_DER'),
      stagingChatOnly: const bool.fromEnvironment(
        'TIMEFIT_AX_STAGING_CHAT_ONLY',
      ),
      scheduleWebOrigin:
          environment == AppEnvironment.staging && webOrigin.isNotEmpty
          ? Uri.parse(webOrigin)
          : null,
      modelProvider: switch (const String.fromEnvironment(
        'TIMEFIT_AX_MODEL_PROVIDER',
        defaultValue: 'openai-api',
      )) {
        'openai-api' => ProductionChatModelProvider.openAiApi,
        'delegated-sdk' => ProductionChatModelProvider.delegatedSdk,
        _ => throw const FormatException('authenticated_chat_provider_invalid'),
      },
    );
  }

  static bool _isStagingOrigin(Uri origin) =>
      isNamedHttpsOrigin(origin) &&
      origin.host != _productionAuthHost &&
      origin.host != timeFitProductionWebHost;

  final AppEnvironment environment;
  final Uri supabaseOrigin;
  final String publishableKey;
  final Uri chatOrigin;
  final bool useDirectory;
  final bool localQa;
  final bool useProductionAuthForStaging;
  final String stagingAxCa;
  final bool stagingChatOnly;
  final ProductionChatModelProvider modelProvider;
  final Uri? scheduleWebOrigin;

  String? get isolatedStorageNamespace =>
      localQa || environment == AppEnvironment.staging
      ? chatNamespaceDigest('$supabaseOrigin|$chatOrigin')
      : null;
}

final class AuthenticatedChatFailure implements Exception {
  const AuthenticatedChatFailure(this.code);
  final String code;
}

final class ChatAuthIdentity {
  ChatAuthIdentity({required this.subject, required this.sessionId}) {
    requireChatUuid(subject);
    requireChatUuid(sessionId);
  }
  final String subject;
  final String sessionId;
  String get binding => '$subject:$sessionId';
  String get storageKey => chatNamespaceDigest(binding);
}

final class ChatOrganization {
  ChatOrganization({required this.id, required this.name}) {
    requireChatUuid(id);
  }
  final String id;
  final String name;
}

enum ChatAccountRole { manager, employee }

final class ChatRegistration {
  const ChatRegistration({
    required this.email,
    required this.password,
    required this.displayName,
    required this.role,
    this.organizationName,
  });

  final String email;
  final String password;
  final String displayName;
  final ChatAccountRole role;
  final String? organizationName;
}

final class ChatAccountSetup {
  const ChatAccountSetup({required this.role, this.employeeCode, this.invite});

  final ChatAccountRole role;
  final String? employeeCode;
  final ChatInvitation? invite;
}

final class ChatInvitation {
  ChatInvitation({required this.id, required this.organizationName}) {
    requireChatUuid(id);
  }

  final String id;
  final String organizationName;
}

String chatNamespaceDigest(String value) =>
    sha256.convert(utf8.encode(value)).toString();

final class VerifiedChatGrant {
  VerifiedChatGrant._(this.scope, this.fence);

  factory VerifiedChatGrant.decode(
    Object? value, {
    required ChatAuthIdentity identity,
    required String organizationId,
    required String conversationId,
  }) {
    const fields = {
      'schemaVersion',
      'active',
      'subject',
      'sessionId',
      'tenantId',
      'conversationId',
      'membershipGrantId',
      'membershipRevision',
      'conversationGrantId',
      'conversationRevision',
    };
    if (value is! Map<String, dynamic> ||
        value.keys.toSet().difference(fields).isNotEmpty ||
        fields.difference(value.keys.toSet()).isNotEmpty ||
        value['schemaVersion'] is! int ||
        value['schemaVersion'] != 1 ||
        value['active'] != true ||
        value['subject'] != identity.subject ||
        value['sessionId'] != identity.sessionId ||
        value['tenantId'] != organizationId ||
        value['conversationId'] != conversationId) {
      throw const AuthenticatedChatFailure('chat_authority_invalid');
    }
    for (final key in ['membershipGrantId', 'conversationGrantId']) {
      if (value[key] is! String) {
        throw const AuthenticatedChatFailure('chat_authority_invalid');
      }
      requireChatUuid(value[key] as String);
    }
    for (final key in ['membershipRevision', 'conversationRevision']) {
      final revision = value[key];
      if (revision is! int || revision < 1 || revision > 9007199254740991) {
        throw const AuthenticatedChatFailure('chat_authority_invalid');
      }
    }
    final keys = fields.toList()..sort();
    final canonical = {for (final key in keys) key: value[key]};
    const authorityFields = {
      'subject',
      'tenantId',
      'conversationId',
      'membershipGrantId',
      'membershipRevision',
      'conversationGrantId',
      'conversationRevision',
    };
    final authorityKeys = authorityFields.toList()..sort();
    final authority = {for (final key in authorityKeys) key: value[key]};
    return VerifiedChatGrant._(
      ProductionChatScope(
        tenantId: organizationId,
        conversationId: conversationId,
        authorityRevision: 'v1.${chatNamespaceDigest(jsonEncode(authority))}',
      ),
      chatNamespaceDigest(jsonEncode(canonical)),
    );
  }

  final ProductionChatScope scope;
  final String fence;
}

enum ChatAuthChange { sessionNotification, revalidate, sessionExpired }

abstract interface class AuthenticatedChatBackend {
  String? get currentBinding;
  Stream<ChatAuthChange> get changes;
  Future<ChatAuthIdentity?> verifyIdentity();
  Future<void> signIn(String email, String password);
  Future<void> register(ChatRegistration registration);
  Future<ChatAccountSetup?> accountSetup(ChatAuthIdentity identity);
  Future<void> acceptInvitation(ChatAuthIdentity identity, String invitationId);
  Future<void> signOut();
  Future<String?> accessToken(ChatAuthIdentity identity);
  Future<List<ChatOrganization>> organizations(ChatAuthIdentity identity);
  Future<VerifiedChatGrant> openConversation(
    ChatAuthIdentity identity,
    ChatOrganization organization,
    String conversationId,
  );
}

final class SupabaseAuthenticatedChatBackend
    implements AuthenticatedChatBackend {
  SupabaseAuthenticatedChatBackend(this.client);
  final SupabaseClient client;

  ChatAuthIdentity? _bindingIdentity() {
    final session = client.auth.currentSession;
    if (session == null) return null;
    try {
      final parts = session.accessToken.split('.');
      if (parts.length != 3 || session.accessToken.length > 8192) return null;
      final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (claims is! Map ||
          claims['sub'] != session.user.id ||
          claims['session_id'] is! String)
        return null;
      // This binding only fences local resources. getUser, the authority RPC,
      // and Python independently authenticate/authorize every server request.
      return ChatAuthIdentity(
        subject: session.user.id,
        sessionId: claims['session_id'] as String,
      );
    } on Object {
      return null;
    }
  }

  @override
  String? get currentBinding => _bindingIdentity()?.binding;
  @override
  Stream<ChatAuthChange> get changes => client.auth.onAuthStateChange.map(
    (state) => switch (state.event) {
      AuthChangeEvent.signedOut
          when state.signOutReason == SignOutReason.sessionExpired ||
              state.signOutReason == SignOutReason.sessionMissing =>
        ChatAuthChange.sessionExpired,
      AuthChangeEvent.initialSession ||
      AuthChangeEvent.signedIn ||
      AuthChangeEvent.signedOut => ChatAuthChange.sessionNotification,
      _ => ChatAuthChange.revalidate,
    },
  );

  @override
  Future<ChatAuthIdentity?> verifyIdentity() async {
    try {
      return await _verifyIdentity();
    } on AuthException catch (error) {
      if (error.statusCode == '401' ||
          error.statusCode == '403' ||
          error is AuthSessionMissingException ||
          const {
            'session_expired',
            'session_not_found',
            'session_missing',
          }.contains(error.code)) {
        throw const AuthenticatedChatFailure('auth_required');
      }
      rethrow;
    }
  }

  Future<ChatAuthIdentity?> _verifyIdentity() async {
    if (client.auth.currentSession == null) return null;
    if (client.auth.currentSession!.isExpired)
      await client.auth.refreshSession();
    final identity = _bindingIdentity();
    if (identity == null) throw const AuthenticatedChatFailure('auth_required');
    final user = (await client.auth.getUser()).user;
    if (user?.id != identity.subject || currentBinding != identity.binding) {
      throw const AuthenticatedChatFailure('auth_session_changed');
    }
    return identity;
  }

  @override
  Future<void> signIn(String email, String password) async {
    try {
      await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } on AuthException catch (error) {
      final code = switch (error.code) {
        'invalid_credentials' => 'invalid_credentials',
        'email_not_confirmed' => 'email_not_confirmed',
        _ =>
          error.statusCode == '429' ? 'account_rate_limited' : 'sign_in_failed',
      };
      throw AuthenticatedChatFailure(code);
    }
  }

  @override
  Future<void> register(ChatRegistration registration) async {
    try {
      final response = await client.functions
          .invoke(
            'register-user',
            body: {
              'email': registration.email.trim().toLowerCase(),
              'password': registration.password,
              'displayName': registration.displayName.trim(),
              'accountType': registration.role.name,
              'organizationName': registration.role == ChatAccountRole.manager
                  ? registration.organizationName?.trim()
                  : null,
            },
          )
          .timeout(const Duration(seconds: 20));
      final data = response.data;
      if (response.status != 201 || data is! Map || data['userId'] is! String) {
        throw const AuthenticatedChatFailure('registration_failed');
      }
      requireChatUuid(data['userId'] as String);
    } on FunctionException catch (error) {
      final details = error.details;
      final reason = details is Map ? details['error'] : null;
      final code = switch (error.status) {
        409 => 'account_exists',
        429 => 'account_rate_limited',
        400
            when const {
              'invalid_signup_input',
              'invalid_role',
              'display_name_required',
              'organization_name_required',
            }.contains(reason) =>
          'registration_input_invalid',
        _ => 'registration_failed',
      };
      throw AuthenticatedChatFailure(code);
    }
  }

  @override
  Future<ChatAccountSetup?> accountSetup(ChatAuthIdentity identity) async {
    final token = await accessToken(identity);
    if (token == null)
      throw const AuthenticatedChatFailure('auth_session_changed');
    final response = await client.functions
        .invoke('get-user-context', headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 12));
    if (currentBinding != identity.binding) {
      throw const AuthenticatedChatFailure('auth_session_changed');
    }
    final data = response.data;
    if (data is! Map) return null;
    final profile = data['profile'];
    if (profile is! Map || profile['id'] != identity.subject) return null;
    final role = switch (profile['role']) {
      'manager' => ChatAccountRole.manager,
      'employee' => ChatAccountRole.employee,
      _ => null,
    };
    if (role == null) return null;
    final employeeCode = profile['employee_code'];
    final invitation = data['invitation'];
    ChatInvitation? invite;
    if (invitation case {
      'status': 'pending',
      'id': final String id,
      'timefit_user_organizations': {'name': final String name},
    } when name.trim().isNotEmpty) {
      invite = ChatInvitation(id: id, organizationName: name.trim());
    }
    return ChatAccountSetup(
      role: role,
      employeeCode: employeeCode is String ? employeeCode : null,
      invite: invite,
    );
  }

  @override
  Future<void> acceptInvitation(
    ChatAuthIdentity identity,
    String invitationId,
  ) async {
    requireChatUuid(invitationId);
    if (currentBinding != identity.binding) {
      throw const AuthenticatedChatFailure('auth_session_changed');
    }
    await client.rpc<Object?>(
      'timefit_user_accept_invitation',
      params: {'p_invitation_id': invitationId},
    );
    if (currentBinding != identity.binding) {
      throw const AuthenticatedChatFailure('auth_session_changed');
    }
  }

  @override
  Future<void> signOut() => client.auth.signOut(scope: SignOutScope.local);

  @override
  Future<String?> accessToken(ChatAuthIdentity identity) async {
    if (currentBinding != identity.binding) return null;
    if (client.auth.currentSession?.isExpired ?? true) {
      await client.auth.refreshSession();
    }
    return currentBinding == identity.binding
        ? client.auth.currentSession?.accessToken
        : null;
  }

  @override
  Future<List<ChatOrganization>> organizations(
    ChatAuthIdentity identity,
  ) async {
    if (currentBinding != identity.binding)
      throw const AuthenticatedChatFailure('auth_session_changed');
    final rows = await client
        .from('timefit_user_memberships')
        .select('organization_id,timefit_user_organizations(name)')
        .eq('user_id', identity.subject)
        .order('joined_at');
    if (currentBinding != identity.binding)
      throw const AuthenticatedChatFailure('auth_session_changed');
    return List.unmodifiable(
      rows.map((row) {
        final organization = row['timefit_user_organizations'];
        final name = organization is Map ? organization['name'] : null;
        return ChatOrganization(
          id: row['organization_id'] as String,
          name: name is String && name.trim().isNotEmpty
              ? name.trim()
              : '이름을 확인할 수 없는 조직',
        );
      }),
    );
  }

  @override
  Future<VerifiedChatGrant> openConversation(
    ChatAuthIdentity identity,
    ChatOrganization organization,
    String conversationId,
  ) async {
    if (currentBinding != identity.binding)
      throw const AuthenticatedChatFailure('auth_session_changed');
    final result = await client.rpc<Object?>(
      'ax_open_private_conversation',
      params: {
        'p_organization_id': organization.id,
        'p_conversation_id': conversationId,
      },
    );
    if (currentBinding != identity.binding)
      throw const AuthenticatedChatFailure('auth_session_changed');
    return VerifiedChatGrant.decode(
      result,
      identity: identity,
      organizationId: organization.id,
      conversationId: conversationId,
    );
  }
}
