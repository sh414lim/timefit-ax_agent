import 'package:flutter/material.dart';

import '../../../../app/theme/ax_hologram_style.dart';

import '../../application/composer_controller.dart';

class ComposerAttachmentChip extends StatelessWidget {
  const ComposerAttachmentChip({
    required this.attachment,
    this.onRemoveFailed,
    this.onRemoveQueued,
    this.onOpen,
    this.hologram = false,
    super.key,
  });

  final ComposerAttachment attachment;
  final VoidCallback? onRemoveFailed;
  final VoidCallback? onRemoveQueued;
  final VoidCallback? onOpen;
  final bool hologram;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    final label = switch (attachment.state) {
      ComposerAttachmentState.queued => '대기 중',
      ComposerAttachmentState.uploading => '업로드 중',
      ComposerAttachmentState.failed => '업로드 실패',
      ComposerAttachmentState.ready => '준비됨',
    };
    final progress = attachment.bytesTotal <= 0
        ? null
        : attachment.bytesSent / attachment.bytesTotal;
    final VoidCallback? remove = switch (attachment.state) {
      ComposerAttachmentState.failed => onRemoveFailed,
      ComposerAttachmentState.queued => onRemoveQueued,
      _ => null,
    };
    final bool canRemove = remove != null;
    return Material(
      key: ValueKey<String>('attachment-${attachment.localId}'),
      color: hologram
          ? style.fill
          : Theme.of(context).colorScheme.surfaceContainerHighest,
      shape: hologram
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
              side: BorderSide(color: style.line),
            )
          : const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(
              key: ValueKey<String>('attachment-status-${attachment.localId}'),
              container: true,
              liveRegion: true,
              label: '첨부 ${attachment.contentType}, $label',
              hint: onOpen == null ? null : '미리보기 열기',
              excludeSemantics: true,
              button: onOpen != null,
              onTap: onOpen,
              child: InkWell(
                onTap: onOpen,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: 12,
                    right: canRemove ? 4 : 12,
                    top: 8,
                    bottom: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (attachment.state == ComposerAttachmentState.uploading)
                        SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            value: progress,
                          ),
                        )
                      else
                        Icon(
                          attachment.state == ComposerAttachmentState.failed
                              ? Icons.error_outline
                              : attachment.state ==
                                    ComposerAttachmentState.ready
                              ? Icons.check_circle_outline
                              : Icons.schedule,
                          size: 18,
                        ),
                      const SizedBox(width: 6),
                      Text('${attachment.contentType} · $label'),
                    ],
                  ),
                ),
              ),
            ),
            if (canRemove)
              IconButton(
                tooltip: attachment.state == ComposerAttachmentState.failed
                    ? '실패한 첨부 제거'
                    : '로컬 첨부 제거',
                constraints: const BoxConstraints.tightFor(
                  width: 44,
                  height: 44,
                ),
                padding: EdgeInsets.zero,
                onPressed: remove,
                icon: const Icon(Icons.close, size: 20),
              ),
          ],
        ),
      ),
    );
  }
}
