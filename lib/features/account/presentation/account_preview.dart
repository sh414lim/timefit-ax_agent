import 'package:flutter/material.dart';

import '../../../app/theme/ax_hologram_style.dart';
import '../../../app/widgets/ax_hologram_chrome.dart';

const _demoEmail = 'demo@example.invalid';

class AxAccountSettingsPage extends StatelessWidget {
  const AxAccountSettingsPage({
    required this.staging,
    this.onDarkModeChanged,
    super.key,
  });

  final bool staging;
  final ValueChanged<bool>? onDarkModeChanged;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    return _Page(
      title: '설정',
      staging: staging,
      children: [
        if (onDarkModeChanged case final setDarkMode?) ...[
          Material(
            color: style.fill,
            borderRadius: BorderRadius.circular(17),
            clipBehavior: Clip.antiAlias,
            child: SwitchListTile.adaptive(
              value: style.dark,
              onChanged: setDarkMode,
              contentPadding: const EdgeInsets.symmetric(horizontal: 15),
              title: Text('다크 모드', style: style.type(15, 20, weight: 700)),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Material(
          color: style.fill,
          borderRadius: BorderRadius.circular(17),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _push(context, AxAccountPreviewPage(staging: staging)),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      spacing: 5,
                      children: [
                        Text(
                          'TimeFit AX 계정',
                          style: style.type(15, 20, weight: 700),
                        ),
                        Text(
                          '계정 화면을 미리 볼 수 있어요.',
                          style: style.type(14, 20, color: style.muted),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: style.muted,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Screens 08–11 are standalone UI previews; no account services are loaded.
class AxAccountPreviewPage extends StatelessWidget {
  const AxAccountPreviewPage({this.staging, super.key});

  final bool? staging;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    return _Page(
      title: '프로필',
      staging: staging,
      preview: true,
      children: [
        const SizedBox(height: 12),
        Center(
          child: CircleAvatar(
            radius: 32,
            backgroundColor: style.fill,
            foregroundColor: style.accent,
            child: const Icon(Icons.person_outline_rounded, size: 32),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '데모 사용자',
          textAlign: TextAlign.center,
          style: style.type(19, 26, weight: 700),
        ),
        const SizedBox(height: 4),
        Text(
          _demoEmail,
          textAlign: TextAlign.center,
          style: style.type(13, 18, color: style.muted),
        ),
        const SizedBox(height: 24),
        _Section(
          title: '계정 설정',
          rows: [
            _Row(
              icon: Icons.edit_outlined,
              title: '프로필 편집',
              onTap: () => _notice(context, '프로필 편집'),
            ),
            _Row(
              icon: Icons.shield_outlined,
              title: '개인정보',
              onTap: () => _push(context, _Privacy(staging: staging)),
            ),
            _Row(
              icon: Icons.notifications_none,
              title: '알림 설정',
              onTap: () => _notice(context, '알림 설정'),
            ),
            _Row(
              icon: Icons.logout,
              title: '로그아웃',
              onTap: () => _notice(context, '로그아웃'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _Section(
          title: '인증 화면 미리보기',
          rows: [
            _Row(
              icon: Icons.login,
              title: '로그인 화면',
              onTap: () => _push(context, _AuthForm(staging: staging)),
            ),
          ],
        ),
      ],
    );
  }
}

void _push(BuildContext context, Widget page) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
}

Future<void> _notice(BuildContext context, String title) => showDialog<void>(
  context: context,
  builder: (context) => axHologramDialog(
    context,
    title: '$title · 미리보기',
    content: const Text('화면만 확인할 수 있어요. 실제 계정이나 데이터는 변경되지 않습니다.'),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('확인'),
      ),
    ],
  ),
);

class _Privacy extends StatelessWidget {
  const _Privacy({required this.staging});

  final bool? staging;

  @override
  Widget build(BuildContext context) => _Page(
    title: '개인정보',
    staging: staging,
    children: [
      const _Hint('아래 정보는 데모용입니다. 실제 계정 정보는 불러오지 않아요.'),
      const SizedBox(height: 16),
      _Section(
        title: '계정 정보',
        rows: [
          const _Row(
            icon: Icons.mail_outline,
            title: '이메일',
            detail: _demoEmail,
          ),
          _Row(
            icon: Icons.lock_outline,
            title: '비밀번호 변경',
            onTap: () => _notice(context, '비밀번호 변경'),
          ),
        ],
      ),
      const SizedBox(height: 16),
      _Section(
        title: '데이터 관리',
        rows: [
          _Row(
            icon: Icons.description_outlined,
            title: '개인정보 처리방침',
            onTap: () => _notice(context, '개인정보 처리방침'),
          ),
          _Row(
            icon: Icons.person_remove_outlined,
            title: '계정 탈퇴 안내',
            onTap: () => _notice(context, '계정 탈퇴 안내'),
          ),
        ],
      ),
    ],
  );
}

class _AuthForm extends StatefulWidget {
  const _AuthForm({required this.staging, this.signup = false});

  final bool? staging;
  final bool signup;

  @override
  State<_AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<_AuthForm> {
  final _form = GlobalKey<FormState>();
  bool _visible = false;
  bool _terms = false;

  bool get _submitEnabled => !widget.signup || _terms;

  void _submit() {
    if (!_submitEnabled || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    _form.currentState!.reset();
    if (_visible || _terms) {
      setState(() {
        _visible = false;
        _terms = false;
      });
    }
    _notice(context, widget.signup ? '회원가입' : '로그인');
  }

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    return _Page(
      title: widget.signup ? '회원가입' : '로그인',
      staging: widget.staging,
      children: [
        const SizedBox(height: 8),
        const Center(child: AxHologramMark(size: 52)),
        const SizedBox(height: 8),
        Text(
          'TimeFit AX',
          textAlign: TextAlign.center,
          style: style.type(20, 26, weight: 700),
        ),
        const SizedBox(height: 14),
        const _Hint('실제 이메일과 비밀번호를 입력하지 마세요. 예시 값으로 입력 형식만 확인할 수 있어요.'),
        const SizedBox(height: 18),
        Form(
          key: _form,
          child: FocusTraversalGroup(
            policy: WidgetOrderTraversalPolicy(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('ax-account-email'),
                  decoration: _input('이메일', hint: _demoEmail),
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  enableSuggestions: false,
                  validator: (value) {
                    final email = value?.trim() ?? '';
                    if (!RegExp(
                      r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                    ).hasMatch(email)) {
                      return '이메일 형식을 확인해 주세요.';
                    }
                    if (!email.toLowerCase().endsWith('@example.invalid')) {
                      return '미리보기에서는 @example.invalid 주소를 사용해 주세요.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('ax-account-password'),
                  decoration: _input(
                    '비밀번호',
                    hint: '테스트용 8자 이상',
                    suffix: IconButton(
                      tooltip: _visible ? '비밀번호 숨기기' : '비밀번호 표시',
                      onPressed: () => setState(() => _visible = !_visible),
                      icon: Icon(
                        _visible ? Icons.visibility_off : Icons.visibility,
                      ),
                    ),
                  ),
                  obscureText: !_visible,
                  textInputAction: TextInputAction.done,
                  autocorrect: false,
                  enableSuggestions: false,
                  onFieldSubmitted: (_) => _submit(),
                  validator: (value) => (value?.trim().length ?? 0) < 8
                      ? '테스트 값은 8자 이상 입력해 주세요.'
                      : null,
                ),
                if (widget.signup) ...[
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    key: const Key('ax-account-terms'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: style.accent,
                    title: const Text(
                      '이용약관 및 개인정보 처리 안내 확인 (필수)',
                      style: TextStyle(fontSize: 13),
                    ),
                    subtitle: const Text('미리보기 체크이며 동의는 저장되지 않아요.'),
                    value: _terms,
                    onChanged: (value) =>
                        setState(() => _terms = value ?? false),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  key: const Key('ax-account-submit'),
                  onPressed: _submitEnabled ? _submit : null,
                  child: Text(widget.signup ? '가입하기' : '로그인'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        if (widget.signup)
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('이미 계정이 있어요'),
          )
        else ...[
          TextButton(
            onPressed: () => _notice(context, '비밀번호 재설정'),
            child: const Text('비밀번호 재설정'),
          ),
          TextButton(
            onPressed: () {
              FocusScope.of(context).unfocus();
              _form.currentState!.reset();
              setState(() => _visible = false);
              _push(context, _AuthForm(staging: widget.staging, signup: true));
            },
            child: const Text('회원가입'),
          ),
        ],
      ],
    );
  }

  InputDecoration _input(
    String label, {
    required String hint,
    Widget? suffix,
  }) => InputDecoration(
    labelText: label,
    hintText: hint,
    errorMaxLines: 2,
    suffixIcon: suffix,
  );
}

class _Page extends StatelessWidget {
  const _Page({
    required this.title,
    required this.staging,
    required this.children,
    this.preview = false,
  });

  final String title;
  final bool? staging;
  final List<Widget> children;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final pad = AxHologramStyle.pagePadding(MediaQuery.sizeOf(context).width);
    final navigator = Navigator.of(context);
    return AxHologramPageFrame(
      staging: staging,
      child: Scaffold(
        appBar: AxHologramHeader(
          title: title,
          onBack: navigator.canPop() ? () => navigator.maybePop() : null,
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(pad, preview ? 12 : 0, pad, 24),
                children: [if (preview) const _Hint('데모 · 미리보기'), ...children],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.fill,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(text, style: style.type(13, 18, color: style.muted)),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.rows});
  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: style.type(13, 18, weight: 700, color: style.muted),
          ),
        ),
        Material(
          color: style.fill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17),
            side: BorderSide(color: style.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) Divider(color: style.line, height: 1),
                rows[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    this.detail,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    return ListTile(
      minTileHeight: 52,
      leading: Icon(icon, color: style.accent, size: 20),
      title: Text(title, style: style.type(14, 20)),
      subtitle: detail == null
          ? null
          : Text(detail!, style: style.type(12, 16, color: style.muted)),
      trailing: onTap == null
          ? null
          : Icon(Icons.chevron_right, color: style.muted, size: 20),
      onTap: onTap,
    );
  }
}
