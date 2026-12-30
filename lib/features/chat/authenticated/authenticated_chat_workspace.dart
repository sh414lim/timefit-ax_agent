import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/widgets/ax_hologram_chrome.dart';
import '../../../app/widgets/ax_hologram_icon.dart';
import '../../home/presentation/widgets/ax_mobile_home.dart';
import '../presentation/chat_screen.dart';
import '../presentation/chat_session_gate.dart';
import 'authenticated_chat_resources.dart';

class AuthenticatedChatWorkspace extends StatefulWidget {
  const AuthenticatedChatWorkspace({
    required this.resources,
    required this.organizationName,
    required this.onSignOut,
    this.accountDeletionAction,
    super.key,
  });

  final AuthenticatedChatResources resources;
  final String organizationName;
  final Future<void> Function() onSignOut;
  final Widget? accountDeletionAction;

  @override
  State<AuthenticatedChatWorkspace> createState() =>
      _AuthenticatedChatWorkspaceState();
}

class _AuthenticatedChatWorkspaceState
    extends State<AuthenticatedChatWorkspace> {
  final _draft = TextEditingController();
  final _focus = FocusNode();
  final _suggestion = ValueNotifier<AxSuggestion?>(null);
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _draft.addListener(_updateSuggestion);
  }

  void _updateSuggestion() {
    if (_suggestion.value?.prompt != _draft.text) _suggestion.value = null;
  }

  void _openRoom() {
    final resources = widget.resources;
    if (!resources.usable) return;
    final name = widget.organizationName;
    _focus.unfocus();
    unawaited(
      ChatSessionOwnedSurfaces.pushOwnedRoute<void>(
        context: context,
        route: MaterialPageRoute(
          builder: (roomContext) => ChatScreen.repository(
            title: name,
            repository: resources.repository,
            conversationId: resources.grant.scope.conversationId,
            composerController: resources.composer,
            connectionController: resources.connection,
            activeDispatch: resources.activeDispatch,
            onOpenGrounding: resources.openGrounding,
            onBack: () => Navigator.of(roomContext).pop(),
            axBranding: true,
            hologram: true,
          ),
        ),
      ),
    );
  }

  Future<void> _send() async {
    final resources = widget.resources;
    final composer = resources.composer;
    if (_saving || composer.isSubmitting || !resources.usable) return;
    final input = _draft.text;
    if (input.trim().isEmpty) return;
    composer.updateDraft(input);
    if (!composer.canSubmit) {
      _showSendError('메시지가 너무 깁니다. 내용을 줄여 주세요.');
      return;
    }
    _focus.unfocus();
    setState(() => _saving = true);
    try {
      await composer.submit();
      if (!mounted || !resources.usable) return;
      if (_draft.text == input) _draft.clear();
      unawaited(resources.wake());
      _openRoom();
    } on Object {
      if (mounted) _showSendError('메시지를 저장하지 못했습니다. 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showSendError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openConversations() {
    if (_saving) return;
    _focus.unfocus();
    unawaited(
      ChatSessionOwnedSurfaces.showOwnedBottomSheet<void>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Text('채팅 목록', style: Theme.of(context).textTheme.titleLarge),
                AxHologramActionRow(
                  icon: AxGlyph.conversations,
                  title: widget.organizationName,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openRoom();
                  },
                ),
                TextButton(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(widget.onSignOut());
                  },
                  child: const Text('로그아웃'),
                ),
                if (widget.accountDeletionAction case final action?) action,
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _draft.dispose();
    _focus.dispose();
    _suggestion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: AxMobileHome(
        controller: _draft,
        focusNode: _focus,
        composerKey: const ValueKey('authenticated-chat-home-composer'),
        selectedSuggestion: _suggestion,
        onSend: _send,
        sendEnabled: !_saving,
        onOpenConversationList: _saving ? null : _openConversations,
        showAttachment: false,
      ),
    ),
  );
}
