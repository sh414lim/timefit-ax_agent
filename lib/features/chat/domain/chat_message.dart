import 'schedule_preview.dart';

enum MessageDeliveryState { pending, uploading, sending, sent, failed }

const groundedMessageIdPrefix = 'production-grounded:';
typedef OpenGrounding =
    Future<GroundedChatResult?> Function(String requestId, String reference);

enum ChatRequestStatus {
  inputRejected,
  deliveryDeferred,
  deliveryFailed,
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
    this.groundingRequestId,
  });

  final String clientMessageId;
  final int? sequence;
  final String body;
  final DateTime displayedAt;
  final bool isMine;
  final MessageDeliveryState deliveryState;
  final ChatRequestStatus? requestStatus;
  final String? groundingRequestId;
}
