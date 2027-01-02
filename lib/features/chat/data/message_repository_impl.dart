import 'dart:async';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/local_repository_session.dart';
import '../domain/chat_message.dart';
import '../domain/repositories/message_repository.dart';

export '../../../core/database/local_repository_session.dart'
    show LocalRepositoryException, LocalRepositoryFailure;

final class MessageRepositoryImpl implements MessageRepository {
  MessageRepositoryImpl({
    required AppDatabase database,
    LocalRepositorySession? session,
    this.showProductionOutcomes = false,
  }) : _database = database,
       _session = session ?? LocalRepositorySession.forDatabase(database);
  final AppDatabase _database;
  final LocalRepositorySession _session;
  final bool showProductionOutcomes;

  List<ChatMessage> _map(List<LocalMessage> rows) =>
      List.unmodifiable(rows.map(_mapMessage));

  ChatMessage _mapMessage(
    LocalMessage row, [
    String? errorCode,
    String? commandState,
  ]) {
    final grounded =
        row.senderKind == 'system' &&
        row.messageKind == 'system' &&
        row.localId.startsWith(groundedMessageIdPrefix);
    return ChatMessage(
      clientMessageId: row.clientMessageId,
      sequence: row.sequence,
      body: grounded ? '' : row.bodyText ?? '',
      displayedAt: (row.serverCreatedAt ?? row.clientCreatedAt).toUtc(),
      isMine: row.senderKind == 'user',
      deliveryState: MessageDeliveryState.values.byName(row.deliveryState),
      groundingRequestId: grounded ? row.bodyText : null,
      requestStatus: _requestStatus(errorCode, commandState),
    );
  }

  List<ChatMessage> _mapProduction(
    List<({LocalMessage message, String? errorCode, String? commandState})>
    rows,
  ) => List.unmodifiable(
    rows.map(
      (row) => _mapMessage(row.message, row.errorCode, row.commandState),
    ),
  );
  static ChatRequestStatus? _requestStatus(String? code, String? state) =>
      switch (code) {
        'production_message_invalid' => ChatRequestStatus.inputRejected,
        'production_transport_unavailable' when state == 'failed_permanent' =>
          ChatRequestStatus.deliveryFailed,
        'production_transport_unavailable' =>
          ChatRequestStatus.deliveryDeferred,
        'production_response_pending' => ChatRequestStatus.responsePending,
        'production_provider_rejected' => ChatRequestStatus.providerRejected,
        'production_dispatch_unknown' ||
        'production_dispatch_started' ||
        'production_outcome_unknown' ||
        'production_model_provider_mismatch_after_dispatch' =>
          ChatRequestStatus.dispatchUnknown,
        _ => null,
      };

  Future<bool> checkRequestStatus(
    String conversationId,
    String requestId, {
    required Future<void> Function() wake,
  }) async {
    if (!showProductionOutcomes) return false;
    final now = DateTime.now().toUtc();
    final select = _database.select(_database.outboxCommands)
      ..where(
        (row) =>
            row.id.equals(requestId) &
            row.clientRequestId.equals(requestId) &
            row.aggregateId.equals(conversationId) &
            row.commandType.equals('local_send_text_v1'),
      );
    final scheduled = await _session.write(_database, () async {
      final row = await select.getSingleOrNull();
      if (row == null ||
          _requestStatus(row.lastErrorCode, row.state) !=
              ChatRequestStatus.dispatchUnknown) {
        return false;
      }
      if (row.state == 'running') return true;
      if (!const {'completed', 'queued', 'retry_wait'}.contains(row.state)) {
        return false;
      }
      // Retain a durable dispatch fence. The production worker will look up
      // this exact request and must not send it if the lookup comes back empty.
      await (_database.update(
        _database.outboxCommands,
      )..where((candidate) => candidate.id.equals(requestId))).write(
        OutboxCommandsCompanion(
          state: const Value('retry_wait'),
          nextAttemptAt: Value(now),
          lastErrorCode: const Value('production_outcome_unknown'),
          updatedAt: Value(now),
        ),
      );
      return true;
    });
    if (!scheduled) return false;
    final result = _session
        .watch(select.watchSingleOrNull)
        .firstWhere(
          (row) =>
              row == null ||
              (row.state != 'running' &&
                  (row.state == 'completed' ||
                      row.state == 'failed_permanent' ||
                      row.state == 'cancelled' ||
                      row.nextAttemptAt.isAfter(now))),
        )
        .timeout(const Duration(seconds: 28), onTimeout: () => null);
    // A wake can fail while the automatic worker still recovers the turn.
    // Only the persisted outcome resolves the check.
    unawaited(Future<void>.sync(wake).onError((Object _, StackTrace _) {}));
    final row = await result;
    return row != null &&
        (row.lastErrorCode == 'production_response_pending' ||
            (row.state == 'completed' &&
                _requestStatus(row.lastErrorCode, row.state) !=
                    ChatRequestStatus.dispatchUnknown));
  }

  @override
  Future<List<ChatMessage>> readCachedMessages(String conversationId) =>
      _session.read(
        () async => showProductionOutcomes
            ? _mapProduction(
                await _database.messageDao
                    .productionTimeline(conversationId)
                    .get(),
              )
            : _map(await _database.messageDao.readTimeline(conversationId)),
      );
  @override
  Stream<List<ChatMessage>> watchCachedMessages(String conversationId) =>
      _session.watch(
        () => showProductionOutcomes
            ? _database.messageDao
                  .productionTimeline(conversationId)
                  .watch()
                  .map(_mapProduction)
            : _database.messageDao.watchTimeline(conversationId).map(_map),
      );
  @override
  Future<void> dispose() => _session.dispose();
}
