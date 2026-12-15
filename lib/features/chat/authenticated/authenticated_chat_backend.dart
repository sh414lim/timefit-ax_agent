import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../infrastructure/production_chat_transport.dart';

final class AuthenticatedChatConfiguration {
  AuthenticatedChatConfiguration({
    required this.supabaseOrigin,
    required this.publishableKey,
    required this.chatOrigin,
    this.useDirectory = false,
    this.localQa = false,
    this.modelProvider = ProductionChatModelProvider.openAiApi,
  }) {
    if (!publishableKey.startsWith('sb_publishable_') ||
        publishableKey.length < 30 ||
        publishableKey.length > 512 ||
        publishableKey.contains(RegExp(r'\s'))) {
      throw const FormatException('authenticated_chat_configuration_invalid');
    }
    if (localQa) {
      if (!kDebugMode ||
          useDirectory ||
          !isLocalChatOrigin(supabaseOrigin) ||
          !isLocalChatOrigin(chatOrigin)) {
        throw const FormatException('authenticated_chat_local_qa_invalid');
      }
    } else if (modelProvider != ProductionChatModelProvider.openAiApi ||
        supabaseOrigin.toString() !=
            'https://xzcvgxnhospcedeebnsf.supabase.co' ||
        chatOrigin.scheme != 'https' ||
        chatOrigin.host.isEmpty ||
        chatOrigin.userInfo.isNotEmpty ||
        chatOrigin.path.isNotEmpty ||
        chatOrigin.hasQuery ||
        chatOrigin.hasFragment ||
        chatOrigin.hasPort) {
      throw const FormatException('authenticated_chat_configuration_invalid');
    }
  }

  factory AuthenticatedChatConfiguration.fromEnvironment() =>
      AuthenticatedChatConfiguration(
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
        modelProvider: switch (const String.fromEnvironment(
          'TIMEFIT_AX_MODEL_PROVIDER',
          defaultValue: 'openai-api',
        )) {
          'openai-api' => ProductionChatModelProvider.openAiApi,
          'delegated-sdk' => ProductionChatModelProvider.delegatedSdk,
          _ => throw const FormatException(
            'authenticated_chat_provider_invalid',
          ),
        },
      );

  final Uri supabaseOrigin;
  final String publishableKey;
  final Uri chatOrigin;
  final bool useDirectory;
  final bool localQa;
  final ProductionChatModelProvider modelProvider;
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

abstract interface class AuthenticatedChatBackend {
  String? get currentBinding;
  Stream<void> get changes;
  Future<ChatAuthIdentity?> verifyIdentity();
  Future<void> signIn(String email, String password);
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
  Stream<void> get changes => client.auth.onAuthStateChange.map((_) {});

  @override
  Future<ChatAuthIdentity?> verifyIdentity() async {
    try {
      return await _verifyIdentity();
    } on AuthException catch (error) {
      if (error.statusCode == '401' ||
          error.statusCode == '403' ||
          error is AuthSessionMissingException) {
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
    await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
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
