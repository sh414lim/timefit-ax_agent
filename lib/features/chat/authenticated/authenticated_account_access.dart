import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/ax_hologram_style.dart';
import '../../../app/widgets/ax_hologram_chrome.dart';
import 'authenticated_chat_backend.dart';
import 'authenticated_chat_controller.dart';

class AuthenticatedAccountAccess extends StatelessWidget {
  const AuthenticatedAccountAccess({
    required this.controller,
    this.accountDeletionAction,
    super.key,
  });

  final AuthenticatedChatController controller;
  final Widget? accountDeletionAction;
  static final _timeFitWeb = Uri.https('timefit-omega.vercel.app', '/');

  Future<void> _openWorkplaceSetup(BuildContext context) async {
    try {
      if (await launchUrl(_timeFitWeb, mode: LaunchMode.externalApplication)) {
        return;
      }
    } on Exception {
      // The user can stay in the app and retry.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('TimeFit 웹을 열지 못했습니다. 다시 시도해 주세요.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AxHologramPageFrame(
    child: Builder(
      builder: (context) {
        final style = AxHologramStyle.of(context);
        final setup = controller.accountSetup;
        final invite = setup?.invite;
        final busy = controller.busy;
        final hasOrganizations = controller.organizations.isNotEmpty;
        final needsModelConsent = controller.needsModelConsent;
        final missingMembership =
            controller.errorCode == 'no_active_membership';
        final title = needsModelConsent
            ? 'OpenAI 데이터 전송 동의'
            : hasOrganizations
            ? '사업장 선택'
            : '사업장 연결';
        return Scaffold(
          backgroundColor: style.canvas,
          appBar: AxHologramHeader(
            trailing: TextButton(
              onPressed: busy ? null : controller.signOut,
              child: const Text('로그아웃'),
            ),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(24),
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: style.type(25, 32, weight: 800),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (busy) const LinearProgressIndicator(),
                    if (controller.errorCode == 'invitation_failed')
                      const _AccessMessage('초대를 수락하지 못했습니다. 초대 상태를 다시 확인해 주세요.')
                    else if (controller.errorCode == 'chat_authority_invalid')
                      const _AccessMessage('이 사업장의 AX 채팅 권한을 확인해 주세요.')
                    else if (controller.errorCode != null && !missingMembership)
                      const _AccessMessage('연결을 확인하지 못했습니다. 다시 확인해 주세요.'),
                    if (needsModelConsent) ...[
                      const _AccessMessage(
                        '답변을 생성할 때 채팅에 입력한 내용과 대화 일부가 OpenAI로 전송될 수 있습니다. '
                        '메시지에 개인 정보가 포함된 경우 그 정보도 함께 전송될 수 있습니다.',
                      ),
                      FilledButton(
                        onPressed: busy ? null : controller.allowModelSharing,
                        child: const Text('동의하고 채팅 시작'),
                      ),
                    ] else
                      for (final organization in controller.organizations)
                        ListTile(
                          title: Text(organization.name),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: busy
                              ? null
                              : () =>
                                    controller.selectOrganization(organization),
                        ),
                    if (!needsModelConsent && invite != null) ...[
                      _AccessMessage('${invite.organizationName}에서 초대를 보냈습니다.'),
                      FilledButton(
                        onPressed: busy ? null : controller.acceptInvitation,
                        child: const Text('초대 수락'),
                      ),
                    ] else if (setup?.role == ChatAccountRole.employee) ...[
                      const _AccessMessage('매장 관리자에게 직원 코드를 전달하고 초대를 받아 주세요.'),
                      if (setup?.employeeCode case final code?)
                        ListTile(
                          title: const Text('내 직원 코드'),
                          subtitle: SelectableText(code),
                          trailing: IconButton(
                            tooltip: '직원 코드 복사',
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: code),
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('직원 코드를 복사했습니다.'),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.copy_outlined),
                          ),
                        ),
                    ] else if (setup?.role == ChatAccountRole.manager) ...[
                      const _AccessMessage(
                        'TimeFit 웹에서 사업장을 설정한 뒤 이 화면에서 다시 확인해 주세요.',
                      ),
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () => _openWorkplaceSetup(context),
                        child: const Text('TimeFit 웹에서 설정'),
                      ),
                    ] else if (missingMembership)
                      const _AccessMessage(
                        '연결된 사업장이 없습니다. 관리자에게 계정의 소속을 확인해 주세요.',
                      ),
                    if (!needsModelConsent)
                      TextButton(
                        onPressed: busy ? null : controller.refresh,
                        child: const Text('다시 확인'),
                      ),
                    if (accountDeletionAction case final action?) action,
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _AccessMessage extends StatelessWidget {
  const _AccessMessage(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Semantics(liveRegion: true, child: Text(message)),
  );
}
