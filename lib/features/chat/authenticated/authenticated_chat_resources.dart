import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/local_repository_session.dart';
import '../application/chat_connection_controller.dart';
import '../application/composer_controller.dart';
import '../application/outbox/command_executor.dart';
import '../application/outbox/outbox_worker.dart';
import '../application/outbox/production_chat_executor.dart';
import '../application/outbox/retry_policy.dart';
import '../application/send_message.dart';
import '../data/message_repository_impl.dart';
import '../domain/schedule_preview.dart';
import '../infrastructure/production_chat_transport.dart';
import 'authenticated_chat_backend.dart';

final class AuthenticatedChatResources {
  AuthenticatedChatResources._({
    required this.database,
    required this.session,
    required this.grant,
    required this.directory,
    required this.api,
    required this.isCurrentSession,
    required this.isAppForeground,
    required this.onAuthorityChanged,
  }) {
    repository = MessageRepositoryImpl(
      database: database,
      session: session,
      showProductionOutcomes: true,
    );
    composer = ComposerController(
      conversationId: grant.scope.conversationId,
      draftByteLimit: productionChatBodyByteLimit,
      draftFitsTransport: productionChatSendFitsFrame,
      mutationAdmission: () => usable,
      submitter: SendMessage(
        database: database,
        session: session,
        clock: _clock,
      ),
    );
    connection = ChatConnectionController(
      onRetry: reconnect,
      initialPhase: ChatConnectionPhase.joining,
      rpcAvailable: false,
    );
    _worker = _newWorker();
  }

  static Future<AuthenticatedChatResources> open({
    required Directory directory,
    required LocalRepositorySession session,
    required VerifiedChatGrant grant,
    required ProductionChatApi api,
    required bool Function() isCurrentSession,
    required bool Function() isAppForeground,
    void Function()? onAuthorityChanged,
  }) async {
    await directory.create(recursive: true);
    final db = AppDatabase(
      NativeDatabase(File('${directory.path}/chat.sqlite')),
    );
    try {
      final now = DateTime.now().toUtc();
      await session.write(
        db,
        () => db
            .into(db.localConversations)
            .insert(
              LocalConversationsCompanion.insert(
                id: grant.scope.conversationId,
                serverCreatedAt: now,
                serverUpdatedAt: now,
                lastSyncedAt: now,
              ),
              mode: InsertMode.insertOrIgnore,
            ),
      );
      return AuthenticatedChatResources._(
        database: db,
        session: session,
        grant: grant,
        directory: directory,
        api: api,
        isCurrentSession: isCurrentSession,
        isAppForeground: isAppForeground,
        onAuthorityChanged: onAuthorityChanged ?? () {},
      );
    } on Object {
      await db.close();
      rethrow;
    }
  }

  final AppDatabase database;
  final LocalRepositorySession session;
  final VerifiedChatGrant grant;
  final Directory directory;
  final ProductionChatApi api;
  final bool Function() isCurrentSession;
  final bool Function() isAppForeground;
  final void Function() onAuthorityChanged;
  late final MessageRepositoryImpl repository;
  late final ComposerController composer;
  late final ChatConnectionController connection;
  final _activeDispatch = ValueNotifier<String?>(null);
  ValueListenable<String?> get activeDispatch => _activeDispatch;
  late OutboxWorker _worker;
  Timer? _timer;
  Future<void>? _activeWake;
  Future<void>? _probe;
  Future<void>? _close;
  bool _valid = true;
  bool _foreground = true;
  bool _reportedAuthorityChange = false;
  bool get usable => _valid && isCurrentSession();
  DateTime _clock() => DateTime.now().toUtc();

  Future<GroundedChatResult?> openGrounding(
    String requestId,
    String reference,
  ) async {
    final transport = api;
    // Grounding authenticates each read with a fresh gateway ticket. It can
    // use the active session while the outbox waits for its admission refresh.
    if (!usable || !isAppForeground() || transport is! GroundedChatApi) {
      return null;
    }
    final answer = await (transport as GroundedChatApi).openGrounding(
      grant.scope,
      requestId,
      reference,
    );
    return usable && isAppForeground() ? answer : null;
  }

  OutboxWorker _newWorker() => OutboxWorker(
    dao: database.outboxDao,
    scope: directory.path,
    clock: _clock,
    retryPolicy: RetryPolicy(() => 0.5),
    executor: _ObservedExecutor(
      ProductionChatExecutor(
        database: database,
        session: session,
        api: api,
        scope: grant.scope,
        isCurrentSession: () => usable,
        clock: _clock,
        onDispatch: (requestId) => _activeDispatch.value = requestId,
      ),
      (result) {
        if (!usable || !_foreground) return;
        if (result.errorCode == 'production_message_invalid') return;
        if (result.errorCode == productionModelProviderMismatch ||
            result.errorCode == productionModelProviderMismatchAfterDispatch) {
          connection.update(
            phase: ChatConnectionPhase.modelProviderMismatch,
            rpcAvailable: false,
          );
          return;
        }
        if (result.errorCode == 'production_authority_changed')
          _authorityChanged();
        final available =
            result.disposition == ExecutionDisposition.completed ||
            (result.disposition == ExecutionDisposition.deferred &&
                result.errorCode == 'production_response_pending');
        connection.update(
          phase: available
              ? ChatConnectionPhase.connected
              : ChatConnectionPhase.disconnected,
          rpcAvailable: available,
        );
      },
    ),
  );

  Future<void> start() async {
    // Claim/finish also update this table. Watching it as a wake signal would
    // feed the worker's own writes back into another claim indefinitely.
    var ticks = 0;
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (connection.state.phase == ChatConnectionPhase.modelProviderMismatch) {
        return;
      }
      ticks++;
      if (ticks % 5 == 0 &&
          connection.state.phase == ChatConnectionPhase.disconnected) {
        unawaited(reconnect());
      } else {
        unawaited(wake());
      }
    });
    await reconnect();
  }

  Future<void> reconnect() {
    if (!usable || !_foreground) return Future<void>.value();
    return _probe ??= _reconnect().whenComplete(() => _probe = null);
  }

  Future<void> _reconnect() async {
    connection.update(phase: ChatConnectionPhase.joining, rpcAvailable: false);
    try {
      // A real authenticated ticket + WSS lookup proves transport availability.
      // Lookup creates no turn and never requests a model response.
      await api.lookup(grant.scope, const Uuid().v4());
      if (!usable || !_foreground) return;
      _reportedAuthorityChange = false;
      _worker.resumeAfterAuthentication();
      connection.update(
        phase: ChatConnectionPhase.connected,
        rpcAvailable: true,
      );
      await wake();
    } on Object catch (error) {
      if (usable && _foreground) {
        final code = error is ProductionChatFailure ? error.code : null;
        connection.update(
          phase: code == productionModelProviderMismatch
              ? ChatConnectionPhase.modelProviderMismatch
              : ChatConnectionPhase.disconnected,
          rpcAvailable: false,
        );
        if (code == 'production_authority_changed') {
          _authorityChanged();
        }
      }
    }
  }

  Future<void> wake() {
    if (!usable ||
        !_foreground ||
        connection.state.phase == ChatConnectionPhase.modelProviderMismatch) {
      return Future<void>.value();
    }
    return _activeWake ??= _worker.wake().whenComplete(
      () => _activeWake = null,
    );
  }

  void _authorityChanged() {
    if (_reportedAuthorityChange) return;
    _reportedAuthorityChange = true;
    onAuthorityChanged();
  }

  void setForeground(bool value) {
    if (!_valid || _foreground == value) return;
    _foreground = value;
    if (!value) {
      _worker.stop();
      connection.update(
        phase: ChatConnectionPhase.background,
        rpcAvailable: false,
      );
    } else {
      _worker = _newWorker();
      unawaited(reconnect());
    }
  }

  void fence() {
    if (!_valid) return;
    _valid = false;
    _worker.stop();
    _timer?.cancel();
    unawaited(session.dispose());
  }

  Future<void> closePreservingData() => _close ??= _closeResources();

  Future<void> _closeResources() async {
    fence();
    await session.dispose();
    await _probe;
    await _activeWake;
    composer.dispose();
    connection.dispose();
    _activeDispatch.dispose();
    await database.close();
  }
}

final class _ObservedExecutor implements CommandExecutor {
  _ObservedExecutor(this.delegate, this.onResult);
  final CommandExecutor delegate;
  final void Function(CommandExecutionResult) onResult;
  @override
  Future<CommandExecutionResult> execute(OutboxExecutionCommand command) async {
    final result = await delegate.execute(command);
    onResult(result);
    return result;
  }
}
