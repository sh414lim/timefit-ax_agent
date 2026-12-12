import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../infrastructure/production_chat_transport.dart';
import 'authenticated_chat_backend.dart';

/// Auth tokens/passwords never enter this metadata or the chat database.
final class AuthenticatedChatStore {
  AuthenticatedChatStore(this.root, {String Function()? conversationId})
    : _conversationId = conversationId ?? (() => const Uuid().v4());
  final Directory root;
  final String Function() _conversationId;

  Directory account(ChatAuthIdentity identity) =>
      Directory('${root.path}/${identity.storageKey}');

  Future<String> conversation(
    ChatAuthIdentity identity,
    String organizationId,
  ) async {
    requireChatUuid(organizationId);
    final directory = Directory('${account(identity).path}/conversations');
    await directory.create(recursive: true);
    final file = File('${directory.path}/$organizationId.json');
    if (await file.exists()) {
      final value = jsonDecode(await file.readAsString());
      if (value is! Map ||
          value.length != 1 ||
          value['conversationId'] is! String) {
        throw const AuthenticatedChatFailure('local_scope_metadata_invalid');
      }
      requireChatUuid(value['conversationId'] as String);
      return value['conversationId'] as String;
    }
    final id = _conversationId();
    requireChatUuid(id);
    final temporary = File('${file.path}.${const Uuid().v4()}.pending');
    await temporary.writeAsString(
      jsonEncode({'conversationId': id}),
      flush: true,
    );
    await temporary.rename(file.path);
    // Persist before the mutating RPC. A timeout retries this same UUID.
    return id;
  }

  Directory namespace(
    ChatAuthIdentity identity,
    VerifiedChatGrant grant,
  ) => Directory(
    '${account(identity).path}/databases/${grant.scope.tenantId}/${grant.fence}',
  );

  Future<String?> selectedOrganization(ChatAuthIdentity identity) async {
    final file = File('${account(identity).path}/selected-organization');
    if (!await file.exists()) return null;
    final id = await file.readAsString();
    requireChatUuid(id);
    return id;
  }

  Future<void> selectOrganization(ChatAuthIdentity identity, String id) async {
    requireChatUuid(id);
    await account(identity).create(recursive: true);
    final file = File('${account(identity).path}/selected-organization');
    final pending = File('${file.path}.pending');
    await pending.writeAsString(id, flush: true);
    await pending.rename(file.path);
  }

  Future<void> purgeIdentity(ChatAuthIdentity identity) async {
    final directory = account(identity);
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  Future<void> purgeNamespace(
    ChatAuthIdentity identity,
    VerifiedChatGrant grant,
  ) async {
    final directory = namespace(identity, grant);
    if (await directory.exists()) await directory.delete(recursive: true);
  }
}
