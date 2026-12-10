import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/theme/timefit_conversation_visual.dart';
import '../../../home/presentation/widgets/brand_asset_slot.dart';
import '../../domain/chat_message.dart';
import 'delivery_badge.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    required this.message,
    this.onRetry,
    this.axBranding = false,
    super.key,
  });

  final ChatMessage message;
  final bool axBranding;
  final Future<bool> Function(String clientMessageId)? onRetry;

  @override
  Widget build(BuildContext context) {
    final String? requestLabel = switch (message.requestStatus) {
      ChatRequestStatus.inputRejected => '메시지가 전송 가능한 크기를 넘었습니다.',
      ChatRequestStatus.responsePending => '답변을 기다리고 있어요.',
      ChatRequestStatus.providerRejected => '답변 요청이 거절됐어요.',
      ChatRequestStatus.dispatchUnknown => '답변 결과를 확인할 수 없어요.',
      null => null,
    };
    final bool canRetry =
        message.isMine &&
        message.deliveryState == MessageDeliveryState.failed &&
        message.requestStatus == null &&
        onRetry != null;
    final ColorScheme colors = Theme.of(context).colorScheme;
    final visual = TimeFitConversationVisual.of(context);
    final brandedMine = axBranding && message.isMine;
    final Color background = message.isMine
        ? (brandedMine ? visual.accentFill : colors.primaryContainer)
        : axBranding
        ? visual.fill
        : colors.surfaceContainerHighest;
    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 320, minHeight: 44),
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: axBranding
            ? BorderRadiusDirectional.only(
                topStart: const Radius.circular(18),
                topEnd: const Radius.circular(18),
                bottomStart: Radius.circular(message.isMine ? 18 : 6),
                bottomEnd: Radius.circular(message.isMine ? 6 : 18),
              )
            : BorderRadius.circular(18),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(
          textTheme: Theme.of(context).textTheme.apply(
            bodyColor: brandedMine ? visual.ink : null,
            displayColor: brandedMine ? visual.ink : null,
          ),
          colorScheme: brandedMine
              ? colors.copyWith(
                  primary: visual.accent,
                  onSurfaceVariant: visual.secondary,
                )
              : colors,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(message.body, style: axBranding ? visual.text(17) : null),
            if (requestLabel != null) ...[
              const SizedBox(height: 4),
              Text(requestLabel, style: Theme.of(context).textTheme.bodySmall),
            ] else if (!axBranding) ...[
              const SizedBox(height: 4),
              ExcludeSemantics(
                child: DeliveryBadge(state: message.deliveryState),
              ),
            ],
            if (canRetry)
              TextButton(
                onPressed: () => unawaited(
                  onRetry!(
                    message.clientMessageId,
                  ).catchError((Object _) => false),
                ),
                child: const Text('다시 시도'),
              ),
          ],
        ),
      ),
    );
    final content =
        axBranding &&
            requestLabel == null &&
            message.deliveryState != MessageDeliveryState.sent
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: message.isMine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              bubble,
              Padding(
                padding: const EdgeInsets.only(right: 4, bottom: 4),
                child: ExcludeSemantics(
                  child: DeliveryBadge(
                    state: message.deliveryState,
                    branded: true,
                  ),
                ),
              ),
            ],
          )
        : bubble;
    return Semantics(
      container: true,
      liveRegion:
          requestLabel != null ||
          message.deliveryState != MessageDeliveryState.sent,
      excludeSemantics: !canRetry,
      explicitChildNodes: canRetry,
      label:
          '${message.isMine ? '내 메시지' : '받은 메시지'}, '
          '${message.body}, ${requestLabel ?? DeliveryBadge(state: message.deliveryState).label}',
      child: message.isMine || !axBranding
          ? Align(
              alignment: message.isMine
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: content,
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Padding(
                  padding: EdgeInsets.only(top: 4, right: 8),
                  child: TimeFitAssetSlot(
                    kind: TimeFitAssetKind.assistantMark,
                    width: 30,
                    height: 30,
                  ),
                ),
                Flexible(child: content),
              ],
            ),
    );
  }
}
