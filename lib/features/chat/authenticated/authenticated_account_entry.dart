import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/ax_hologram_style.dart';
import '../../../app/widgets/ax_hologram_chrome.dart';
import 'authenticated_chat_backend.dart';
import 'authenticated_chat_controller.dart';

class AuthenticatedAccountLoading extends StatelessWidget {
  const AuthenticatedAccountLoading({required this.progress, super.key});

  final AccountEntryProgress progress;

  @override
  Widget build(BuildContext context) {
    final label = switch (progress) {
      AccountEntryProgress.signingIn => '로그인 중',
      AccountEntryProgress.preparingWorkspace ||
      AccountEntryProgress.enteringWorkspace => '워크스페이스 준비 중',
      AccountEntryProgress.restoringSession => '로그인 세션 복원 중',
    };
    return AxHologramPageFrame(
      key: const ValueKey('ax-account-transition'),
      child: Builder(
        builder: (context) {
          final style = AxHologramStyle.of(context);
          return Scaffold(
            backgroundColor: style.canvas,
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Semantics(
                    container: true,
                    liveRegion: true,
                    label: label,
                    child: ExcludeSemantics(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 16,
                        children: [
                          const AxHologramMark(size: 72),
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            style: style.type(18, 24, weight: 700),
                          ),
                          if (!MediaQuery.disableAnimationsOf(context))
                            const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class AuthenticatedAccountEntry extends StatefulWidget {
  const AuthenticatedAccountEntry({required this.controller, super.key});

  final AuthenticatedChatController controller;

  @override
  State<AuthenticatedAccountEntry> createState() =>
      _AuthenticatedAccountEntryState();
}

class _AuthenticatedAccountEntryState extends State<AuthenticatedAccountEntry> {
  static final _emailFormat = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _organization = TextEditingController();
  final _password = TextEditingController();
  ChatAccountRole _role = ChatAccountRole.employee;
  bool _registering = false;
  bool _passwordVisible = false;
  bool _submitting = false;
  String? _error;
  String? _notice;

  bool get _busy =>
      _submitting ||
      widget.controller.busy ||
      widget.controller.entryProgress != null;

  void _switchMode({String? notice}) {
    if (_submitting && notice == null) return;
    FocusScope.of(context).unfocus();
    TextInput.finishAutofillContext(shouldSave: false);
    setState(() {
      _registering = !_registering;
      _passwordVisible = false;
      _password.clear();
      _error = null;
      _notice = notice;
    });
  }

  String _message(String? code) => switch (code) {
    'invalid_credentials' => '이메일 또는 비밀번호를 다시 확인해 주세요.',
    'email_not_confirmed' => '이메일 인증을 완료한 뒤 로그인해 주세요.',
    'account_exists' => '이미 가입된 이메일입니다. 기존 계정으로 로그인해 주세요.',
    'account_rate_limited' => '요청이 많습니다. 잠시 뒤 다시 시도해 주세요.',
    'registration_input_invalid' => '입력한 가입 정보를 다시 확인해 주세요.',
    _ =>
      _registering
          ? '가입을 확인하지 못했습니다. 다시 시도하거나 로그인해 주세요.'
          : '로그인하지 못했습니다. 연결을 확인한 뒤 다시 시도해 주세요.',
  };

  Future<void> _submit() async {
    if (_busy || _form.currentState?.validate() != true) return;
    final controller = widget.controller;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      if (_registering) {
        final registered = await controller.register(
          ChatRegistration(
            email: _email.text,
            password: _password.text,
            displayName: _name.text,
            role: _role,
            organizationName: _organization.text,
          ),
        );
        if (!mounted) return;
        if (registered) {
          _switchMode(notice: '가입이 완료됐습니다. 같은 이메일로 로그인해 주세요.');
          return;
        }
      } else {
        final result = await controller.signIn(_email.text, _password.text);
        if (mounted && !controller.hasVerifiedIdentity && result != null) {
          setState(() => _error = _message(result));
        }
        return;
      }
      setState(() => _error = _message(controller.errorCode));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    _organization.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.controller.entryProgress;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: progress != null,
          child: ExcludeSemantics(
            excluding: progress != null,
            child: AbsorbPointer(
              absorbing: progress != null,
              child: _buildForm(),
            ),
          ),
        ),
        if (progress != null)
          Positioned.fill(
            child: AuthenticatedAccountLoading(progress: progress),
          ),
      ],
    );
  }

  Widget _buildForm() => AxHologramPageFrame(
    child: Builder(
      builder: (context) {
        final style = AxHologramStyle.of(context);
        final title = _registering ? '회원가입' : '로그인';
        final savedSessionIssue = _registering
            ? null
            : widget.controller.savedSessionIssue;
        final error =
            _error ??
            switch (savedSessionIssue) {
              SavedSessionIssue.needsSignIn =>
                '저장된 로그인 세션이 끝났습니다. 다시 로그인해 주세요.',
              SavedSessionIssue.unavailable =>
                '저장된 로그인 세션을 확인하지 못했습니다. 연결을 확인한 뒤 다시 시도해 주세요.',
              null => null,
            };
        final subtitle = _registering
            ? '가입 후 사업장을 설정하거나 초대를 수락할 수 있어요.'
            : '기존 TimeFit 계정으로 계속하세요.';
        return PopScope(
          canPop: !_registering && !_busy,
          onPopInvokedWithResult: (popped, _) {
            if (!popped && _registering && !_busy) _switchMode();
          },
          child: Scaffold(
            backgroundColor: style.canvas,
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 20,
                      children: [
                        Column(
                          spacing: 9,
                          children: [
                            const AxHologramMark(size: 58),
                            Text(
                              'TimeFit AX',
                              style: style.type(18, 24, weight: 700),
                            ),
                            Semantics(
                              header: true,
                              child: Text(
                                title,
                                style: style.type(29, 36, weight: 800),
                              ),
                            ),
                            Text(
                              subtitle,
                              textAlign: TextAlign.center,
                              style: style.type(14, 20, color: style.muted),
                            ),
                          ],
                        ),
                        if (_notice case final notice?)
                          Semantics(liveRegion: true, child: Text(notice)),
                        AutofillGroup(
                          onDisposeAction: AutofillContextAction.cancel,
                          child: Form(
                            key: _form,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 14,
                              children: [
                                TextFormField(
                                  key: const ValueKey('ax-account-email'),
                                  controller: _email,
                                  enabled: !_busy,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.email],
                                  autocorrect: false,
                                  decoration: const InputDecoration(
                                    labelText: '이메일',
                                  ),
                                  validator: (value) =>
                                      _emailFormat.hasMatch(value?.trim() ?? '')
                                      ? null
                                      : '이메일 주소를 입력해 주세요.',
                                ),
                                if (_registering) ..._registrationFields(),
                                TextFormField(
                                  key: const ValueKey('ax-account-password'),
                                  controller: _password,
                                  enabled: !_busy,
                                  obscureText: !_passwordVisible,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  textInputAction: TextInputAction.done,
                                  autofillHints: [
                                    _registering
                                        ? AutofillHints.newPassword
                                        : AutofillHints.password,
                                  ],
                                  onFieldSubmitted: (_) => unawaited(_submit()),
                                  decoration: InputDecoration(
                                    labelText: '비밀번호',
                                    helperText: _registering ? '8자 이상' : null,
                                    suffixIcon: IconButton(
                                      tooltip: _passwordVisible
                                          ? '비밀번호 숨기기'
                                          : '비밀번호 보기',
                                      onPressed: _busy
                                          ? null
                                          : () => setState(
                                              () => _passwordVisible =
                                                  !_passwordVisible,
                                            ),
                                      icon: Icon(
                                        _passwordVisible
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                      ),
                                    ),
                                  ),
                                  validator: (value) {
                                    if (value == null || value.isEmpty)
                                      return '비밀번호를 입력해 주세요.';
                                    if (_registering && value.length < 8)
                                      return '비밀번호를 8자 이상 입력해 주세요.';
                                    return null;
                                  },
                                ),
                                if (error != null)
                                  Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      error,
                                      style: TextStyle(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.error,
                                      ),
                                    ),
                                  ),
                                FilledButton(
                                  key: const ValueKey('ax-account-submit'),
                                  onPressed: _busy ? null : _submit,
                                  child: Text(_busy ? '확인 중…' : title),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (savedSessionIssue == SavedSessionIssue.unavailable)
                          OutlinedButton(
                            onPressed: _busy
                                ? null
                                : widget.controller.restoreSession,
                            child: const Text('세션 다시 확인'),
                          ),
                        TextButton(
                          onPressed: _busy ? null : _switchMode,
                          child: Text(
                            _registering ? '기존 계정으로 로그인' : '새 계정 만들기',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  List<Widget> _registrationFields() => [
    TextFormField(
      key: const ValueKey('ax-account-name'),
      controller: _name,
      enabled: !_busy,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.name],
      decoration: const InputDecoration(labelText: '이름'),
      validator: (value) =>
          (value?.trim().isEmpty ?? true) ? '이름을 입력해 주세요.' : null,
    ),
    DropdownButtonFormField<ChatAccountRole>(
      key: const ValueKey('ax-account-role'),
      initialValue: _role,
      isExpanded: true,
      decoration: const InputDecoration(labelText: '계정 유형'),
      items: const [
        DropdownMenuItem(value: ChatAccountRole.employee, child: Text('직원')),
        DropdownMenuItem(value: ChatAccountRole.manager, child: Text('매장 운영자')),
      ],
      onChanged: _busy
          ? null
          : (role) {
              if (role != null) setState(() => _role = role);
            },
    ),
    if (_role == ChatAccountRole.manager)
      TextFormField(
        key: const ValueKey('ax-account-organization'),
        controller: _organization,
        enabled: !_busy,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(labelText: '사업장 이름'),
        validator: (value) =>
            (value?.trim().isEmpty ?? true) ? '사업장 이름을 입력해 주세요.' : null,
      ),
  ];
}
