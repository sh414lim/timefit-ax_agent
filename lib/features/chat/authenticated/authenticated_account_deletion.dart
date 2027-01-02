import 'package:flutter/material.dart';

import '../infrastructure/production_chat_transport.dart';
import 'authenticated_chat_backend.dart';

final class AccountDeletionReceipt {
  const AccountDeletionReceipt(this.id);

  factory AccountDeletionReceipt.fromResponse(Object? value) {
    if (value case {'requestId': final String id, 'status': 'pending'}) {
      requireChatUuid(id);
      return AccountDeletionReceipt(id);
    }
    throw const FormatException('Invalid account deletion receipt');
  }

  final String id;
}

final class AuthenticatedAccountDeletion {
  const AuthenticatedAccountDeletion(this.backend);

  final SupabaseAuthenticatedChatBackend backend;

  Future<AccountDeletionReceipt?> status(ChatAuthIdentity identity) async {
    final result = await _call(identity, 'timefit_account_deletion_status_v1');
    return result == null ? null : AccountDeletionReceipt.fromResponse(result);
  }

  Future<AccountDeletionReceipt> request(ChatAuthIdentity identity) async {
    return AccountDeletionReceipt.fromResponse(
      await _call(identity, 'timefit_request_account_deletion_v1'),
    );
  }

  Future<Object?> _call(ChatAuthIdentity identity, String rpc) async {
    final token = await backend.accessToken(identity);
    if (token == null) {
      throw const AuthenticatedChatFailure('auth_session_changed');
    }
    final result = await backend.client
        .rpc<Object?>(rpc)
        .setHeader('Authorization', 'Bearer $token')
        .timeout(const Duration(seconds: 12));
    if (backend.currentBinding != identity.binding) {
      throw const AuthenticatedChatFailure('auth_session_changed');
    }
    return result;
  }
}

class AccountDeletionAction extends StatefulWidget {
  const AccountDeletionAction({
    required this.loadStatus,
    required this.requestDeletion,
    super.key,
  });

  final Future<AccountDeletionReceipt?> Function() loadStatus;
  final Future<AccountDeletionReceipt> Function() requestDeletion;

  @override
  State<AccountDeletionAction> createState() => _AccountDeletionActionState();
}

class _AccountDeletionActionState extends State<AccountDeletionAction> {
  bool _busy = false;

  Future<void> _open() async {
    final requestDeletion = widget.requestDeletion;
    setState(() => _busy = true);
    try {
      var receipt = await widget.loadStatus();
      if (!mounted) return;
      if (receipt == null) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('계정 삭제를 요청할까요?'),
            content: const Text(
              '계정과 개인 데이터 삭제를 요청합니다. 보존이 필요한 업무 기록을 확인한 뒤 처리합니다.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialog).pop(false),
                child: const Text('취소'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialog).pop(true),
                child: const Text('삭제 요청 보내기'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
        receipt = await requestDeletion();
        if (!mounted) return;
      }
      final receiptId = receipt.id;
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('계정 삭제 요청 접수'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('삭제 요청이 접수되어 처리 대기 중입니다.'),
              const SizedBox(height: 12),
              const Text('접수번호'),
              SelectableText(receiptId),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(),
              child: const Text('확인'),
            ),
          ],
        ),
      );
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('삭제 요청을 확인하지 못했습니다. 다시 시도해 주세요.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: _busy ? null : _open,
    child: Text(_busy ? '계정 삭제 요청 확인 중' : '계정 삭제'),
  );
}
