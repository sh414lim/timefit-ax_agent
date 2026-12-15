import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' show BaseRequest;
import 'package:http/io_client.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../application/chat_session_coordinator.dart';
import '../infrastructure/production_chat_directory.dart';
import '../infrastructure/production_chat_transport.dart';
import '../presentation/chat_screen.dart';
import '../presentation/chat_session_gate.dart';
import 'authenticated_chat_backend.dart';
import 'authenticated_chat_controller.dart';
import 'authenticated_chat_store.dart';

Future<void> runAuthenticatedChatApp() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final config = AuthenticatedChatConfiguration.fromEnvironment();
    final qaContext = config.localQa ? _localQaTrust() : null;
    final qaNamespace = config.localQa
        ? chatNamespaceDigest('${config.supabaseOrigin}|${config.chatOrigin}')
        : null;
    final supabase = await Supabase.initialize(
      url: config.supabaseOrigin.toString(),
      publishableKey: config.publishableKey,
      httpClient: qaContext == null
          ? null
          : _LocalQaAuthClient(config.supabaseOrigin.origin, qaContext),
      authOptions: qaNamespace == null
          ? const FlutterAuthClientOptions()
          : FlutterAuthClientOptions(
              localStorage: SharedPreferencesLocalStorage(
                persistSessionKey: 'timefit-ax-local-qa-$qaNamespace',
              ),
            ),
      debug: false,
    );
    final backend = SupabaseAuthenticatedChatBackend(supabase.client);
    final support = await getApplicationSupportDirectory();
    final controller = AuthenticatedChatController(
      backend: backend,
      store: AuthenticatedChatStore(
        Directory(
          qaNamespace == null
              ? '${support.path}/authenticated-chat-v1'
              : '${support.path}/authenticated-chat-qa-v1/$qaNamespace',
        ),
      ),
      apiFactory: (identity) {
        Future<String?> token() => backend.accessToken(identity);
        ProductionChatApi transport(Uri origin) => ProductionChatTransport(
          origin: origin,
          allowedHosts: {origin.authority},
          accessToken: token,
          modelProvider: config.modelProvider,
          clientFactory: qaContext == null
              ? null
              : () => HttpClient(context: qaContext),
        );
        if (!config.useDirectory) return transport(config.chatOrigin);
        final directory = ProductionChatDirectory(accessToken: token);
        return DirectoryProductionChatApi(
          resolve: directory.resolve,
          transport: transport,
        );
      },
    );
    runApp(AuthenticatedChatApp(controller: controller));
  } on Object {
    runApp(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: SafeArea(
            child: Center(child: Text('연결 설정을 확인한 뒤 앱을 다시 실행해 주세요.')),
          ),
        ),
      ),
    );
  }
}

SecurityContext _localQaTrust() {
  const certificate = String.fromEnvironment('TIMEFIT_AX_LOCAL_QA_CA_DER');
  if (certificate.isEmpty || certificate.length > 16384) {
    throw const FormatException('authenticated_chat_local_qa_ca_invalid');
  }
  return SecurityContext()
    ..setTrustedCertificatesBytes(base64Decode(certificate));
}

final class _LocalQaAuthClient extends IOClient {
  _LocalQaAuthClient(this._origin, SecurityContext context)
    : super(HttpClient(context: context)..findProxy = (_) => 'DIRECT');

  final String _origin;

  @override
  Future<IOStreamedResponse> send(BaseRequest request) {
    if (request.url.origin != _origin) {
      throw const FormatException('authenticated_chat_local_qa_origin_invalid');
    }
    request.followRedirects = false;
    return super.send(request);
  }
}

class AuthenticatedChatApp extends StatefulWidget {
  const AuthenticatedChatApp({required this.controller, super.key});
  final AuthenticatedChatController controller;
  @override
  State<AuthenticatedChatApp> createState() => _AuthenticatedChatAppState();
}

class _AuthenticatedChatAppState extends State<AuthenticatedChatApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed)
      widget.controller.setForeground(true);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      widget.controller.setForeground(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(widget.controller.closePreservingData());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'TimeFit AX',
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    home: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final resources = controller.resources;
        if (controller.state == LocalChatSessionState.cleanupPending) {
          return Scaffold(
            body: ChatSessionGate(
              coordinator: controller,
              child: const SizedBox.shrink(),
            ),
          );
        }
        if (resources?.usable == true) {
          return Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          controller.organization?.name ?? 'TimeFit AX',
                        ),
                      ),
                      TextButton(
                        onPressed: controller.busy ? null : controller.signOut,
                        child: const Text('로그아웃'),
                      ),
                    ],
                  ),
                  Expanded(
                    child: ChatSessionGate(
                      coordinator: controller,
                      child: ChatScreen.repository(
                        title: 'TimeFit AX',
                        repository: resources!.repository,
                        conversationId: resources.grant.scope.conversationId,
                        composerController: resources.composer,
                        connectionController: resources.connection,
                        onOpenGrounding: resources.openGrounding,
                        axBranding: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        if (controller.identity == null)
          return _LoginScreen(controller: controller);
        return Scaffold(
          appBar: AppBar(
            title: const Text('TimeFit AX'),
            actions: [
              TextButton(
                onPressed: controller.busy ? null : controller.signOut,
                child: const Text('로그아웃'),
              ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(24),
                children: [
                  const Text('채팅할 조직을 선택해 주세요.'),
                  if (controller.busy) const LinearProgressIndicator(),
                  if (controller.errorCode != null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('연결을 완료하지 못했습니다. 네트워크와 조직 접근 권한을 확인해 주세요.'),
                    ),
                  for (final organization in controller.organizations)
                    ListTile(
                      title: Text(organization.name),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: controller.busy
                          ? null
                          : () => controller.selectOrganization(organization),
                    ),
                  TextButton(
                    onPressed: controller.busy ? null : controller.refresh,
                    child: const Text('다시 확인'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _LoginScreen extends StatefulWidget {
  const _LoginScreen({required this.controller});
  final AuthenticatedChatController controller;
  @override
  State<_LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<_LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final password = _password.text;
    _password.clear();
    FocusScope.of(context).unfocus();
    await widget.controller.signIn(_email.text, password);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'TimeFit AX 로그인',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                const Text('기존 TimeFit 계정으로 로그인해 주세요.'),
                const SizedBox(height: 24),
                TextField(
                  controller: _email,
                  enabled: !widget.controller.busy,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  textCapitalization: TextCapitalization.none,
                  decoration: const InputDecoration(labelText: '이메일'),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _password,
                  enabled: !widget.controller.busy,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(labelText: '비밀번호'),
                  onSubmitted: (_) {
                    if (!widget.controller.busy) unawaited(_login());
                  },
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: widget.controller.busy ? null : _login,
                  child: Text(widget.controller.busy ? '확인 중…' : '로그인'),
                ),
                if (widget.controller.errorCode != null)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: Text('로그인하지 못했습니다. 계정과 네트워크를 확인해 주세요.'),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
