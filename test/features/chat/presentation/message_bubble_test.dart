import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timefit_native/features/chat/domain/chat_message.dart';
import 'package:timefit_native/features/chat/presentation/widgets/message_bubble.dart';

void main() {
  testWidgets('hologram bubbles distinguish persisted chat outcomes', (
    tester,
  ) async {
    for (final (status, label) in [
      (ChatRequestStatus.inputRejected, '메시지가 전송 가능한 크기를 넘었습니다.'),
      (ChatRequestStatus.responsePending, '답변을 기다리고 있어요.'),
      (ChatRequestStatus.providerRejected, '답변 요청이 거절됐어요.'),
      (ChatRequestStatus.dispatchUnknown, '답변 결과를 확인할 수 없어요.'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MessageBubble(
              hologram: true,
              onRetry: (_) async => true,
              message: ChatMessage(
                clientMessageId: 'synthetic-message',
                sequence: 1,
                body: '합성 질문',
                displayedAt: DateTime.utc(2026, 12, 10),
                isMine: true,
                deliveryState: status == ChatRequestStatus.inputRejected
                    ? MessageDeliveryState.failed
                    : MessageDeliveryState.sent,
                requestStatus: status,
              ),
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('ax-user-bubble')), findsOneWidget);
      expect(find.text(label), findsOneWidget);
      expect(find.text('전송됨'), findsNothing);
      expect(find.text('다시 시도'), findsNothing);
    }
  });
}
