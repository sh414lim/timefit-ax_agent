enum MessageDeliveryState { pending, uploading, sending, sent, failed }

enum ChatRequestStatus {
  inputRejected,
  responsePending,
  providerRejected,
  dispatchUnknown,
}

class ChatMessage {
  const ChatMessage({
    required this.clientMessageId,
    required this.sequence,
    required this.body,
    required this.displayedAt,
    required this.isMine,
    required this.deliveryState,
    this.requestStatus,
  });

  final String clientMessageId;
  final int? sequence;
  final String body;
  final DateTime displayedAt;
  final bool isMine;
  final MessageDeliveryState deliveryState;
  final ChatRequestStatus? requestStatus;
}
