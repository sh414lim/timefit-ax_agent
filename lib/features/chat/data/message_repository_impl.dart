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

  ChatMessage _mapMessage(LocalMessage row, [String? errorCode]) {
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
      requestStatus: switch (errorCode) {
        'production_message_invalid' => ChatRequestStatus.inputRejected,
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
      },
    );
  }

  List<ChatMessage> _mapProduction(
    List<({LocalMessage message, String? errorCode})> rows,
  ) => List.unmodifiable(
    rows.map((row) => _mapMessage(row.message, row.errorCode)),
  );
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
