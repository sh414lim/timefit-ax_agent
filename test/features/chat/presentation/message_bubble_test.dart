import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timefit_native/features/chat/domain/chat_message.dart';
import 'package:timefit_native/features/chat/presentation/widgets/message_list.dart';

void main() {
  testWidgets('hologram separates persisted delivery and reply outcomes', (
    tester,
  ) async {
    for (final (status, delivery, label, reply) in [
      (
        ChatRequestStatus.inputRejected,
        MessageDeliveryState.failed,
        '메시지가 전송 가능한 크기를 넘었습니다.',
        null,
      ),
      (
        ChatRequestStatus.responsePending,
        MessageDeliveryState.sent,
        '전송됨',
        '답변을 준비하고 있어요',
      ),
      (
        ChatRequestStatus.providerRejected,
        MessageDeliveryState.sent,
        '전송됨',
        '답변을 받지 못했어요',
      ),
      (
        ChatRequestStatus.dispatchUnknown,
        MessageDeliveryState.sent,
        '전송됨',
        '답변 결과를 확인할 수 없어요',
      ),
      (
        ChatRequestStatus.dispatchUnknown,
        MessageDeliveryState.pending,
        '전송 확인 필요',
        '전송 여부를 확인할 수 없어요',
      ),
      (
        ChatRequestStatus.deliveryFailed,
        MessageDeliveryState.failed,
        '전송 실패',
        '메시지를 보내지 못했어요',
      ),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Scaffold(
            body: MessageList(
              hologram: true,
              onRetry: (_) async => true,
              messages: [
                ChatMessage(
                  clientMessageId: 'synthetic-message',
                  sequence: delivery == MessageDeliveryState.sent ? 1 : null,
                  body: '합성 질문',
                  displayedAt: DateTime.utc(2026, 12, 10),
                  isMine: true,
                  deliveryState: delivery,
                  requestStatus: status,
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('ax-user-bubble')), findsOneWidget);
      expect(find.text(label), findsOneWidget);
      if (reply != null) expect(find.text(reply), findsOneWidget);
      expect(
        find.text('다시 보내기'),
        status == ChatRequestStatus.deliveryFailed
            ? findsOneWidget
            : findsNothing,
      );
    }
  });
}
