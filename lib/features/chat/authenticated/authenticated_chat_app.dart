import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' show BaseRequest;
import 'package:http/io_client.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/widgets/ax_hologram_chrome.dart';
import '../../../src/app_environment.dart';
import '../application/chat_session_coordinator.dart';
import '../infrastructure/production_chat_directory.dart';
import '../infrastructure/production_chat_transport.dart';
import '../presentation/chat_session_gate.dart';
import 'authenticated_account_access.dart';
import 'authenticated_account_deletion.dart';
import 'authenticated_account_entry.dart';
import 'authenticated_chat_backend.dart';
import 'authenticated_chat_controller.dart';
import 'authenticated_chat_store.dart';
import 'authenticated_chat_workspace.dart';
import 'local_qa_trust.dart';

Future<void> runAuthenticatedChatApp(AppEnvironment environment) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final config = AuthenticatedChatConfiguration.fromEnvironment(environment);
    final qaContext = config.localQa
        ? createLocalQaTrust(
            const String.fromEnvironment('TIMEFIT_AX_LOCAL_QA_CA_DER'),
          )
        : null;
    final axContext = config.stagingAxCa.isEmpty
        ? qaContext
        : createLocalQaTrust(config.stagingAxCa);
    final namespace = config.isolatedStorageNamespace;
    final authStoragePrefix = config.localQa
        ? 'timefit-ax-local-qa'
        : 'timefit-ax-staging';
    final chatStorageDirectory = config.localQa
        ? 'authenticated-chat-qa-v1'
        : 'authenticated-chat-staging-v1';
    final supabase = await Supabase.initialize(
      url: config.supabaseOrigin.toString(),
      publishableKey: config.publishableKey,
      httpClient: namespace == null
          ? null
          : _PinnedAuthClient(config.supabaseOrigin.origin, qaContext),
      authOptions: namespace == null
          ? const FlutterAuthClientOptions()
          : FlutterAuthClientOptions(
              localStorage: SharedPreferencesLocalStorage(
                persistSessionKey: '$authStoragePrefix-$namespace',
              ),
            ),
      debug: false,
    );
    final backend = SupabaseAuthenticatedChatBackend(supabase.client);
    final support = await getApplicationSupportDirectory();
    final controller = AuthenticatedChatController(
      backend: backend,
      modelConsentPreferences: environment == AppEnvironment.production
          ? await SharedPreferences.getInstance()
          : null,
      store: AuthenticatedChatStore(
        Directory(
          namespace == null
              ? '${support.path}/authenticated-chat-v1'
              : '${support.path}/$chatStorageDirectory/$namespace',
        ),
      ),
      apiFactory: (identity) {
        Future<String?> token() => backend.accessToken(identity);
        ProductionChatApi transport(Uri origin) => ProductionChatTransport(
          origin: origin,
          allowedHosts: {origin.authority},
          accessToken: token,
          modelProvider: config.modelProvider,
          staging: environment == AppEnvironment.staging,
          requireSchedulePreview: !config.stagingChatOnly,
          scheduleWebOrigin: config.scheduleWebOrigin,
          clientFactory: axContext == null
              ? null
              : () => HttpClient(context: axContext),
        );
        if (!config.useDirectory) return transport(config.chatOrigin);
        final directory = ProductionChatDirectory(accessToken: token);
        return DirectoryProductionChatApi(
          resolve: directory.resolve,
          transport: transport,
        );
      },
    );
    runApp(
      AuthenticatedChatApp(
        controller: controller,
        accountDeletion: environment == AppEnvironment.production
            ? AuthenticatedAccountDeletion(backend)
            : null,
      ),
    );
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

final class _PinnedAuthClient extends IOClient {
  _PinnedAuthClient(this._origin, SecurityContext? context)
    : super(HttpClient(context: context)..findProxy = (_) => 'DIRECT');

  final String _origin;

  @override
  Future<IOStreamedResponse> send(BaseRequest request) {
    if (request.url.origin != _origin) {
      throw const FormatException('authenticated_chat_auth_origin_invalid');
    }
    request.followRedirects = false;
    return super.send(request);
  }
}

class AuthenticatedChatApp extends StatefulWidget {
  const AuthenticatedChatApp({
    required this.controller,
    this.accountDeletion,
    super.key,
  });
  final AuthenticatedChatController controller;
  final AuthenticatedAccountDeletion? accountDeletion;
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
    themeMode: ThemeMode.dark,
    home: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final resources = controller.resources;
        final deletion = widget.accountDeletion;
        final identity = controller.identity;
        final accountDeletionAction =
            deletion != null &&
                identity != null &&
                controller.hasVerifiedIdentity
            ? AccountDeletionAction(
                key: ValueKey(identity.binding),
                loadStatus: () => deletion.status(identity),
                requestDeletion: () => deletion.request(identity),
              )
            : null;
        if (controller.state == LocalChatSessionState.cleanupPending) {
          return Scaffold(
            body: ChatSessionGate(
              coordinator: controller,
              child: const SizedBox.shrink(),
            ),
          );
        }
        final entry = controller.entryProgress;
        if (entry != null) {
          return switch (entry) {
            AccountEntryProgress.restoringSession ||
            AccountEntryProgress.enteringWorkspace =>
              AuthenticatedAccountLoading(progress: entry),
            AccountEntryProgress.signingIn ||
            AccountEntryProgress.preparingWorkspace =>
              AuthenticatedAccountEntry(controller: controller),
          };
        }
        if (resources != null && resources.usable) {
          return AxHologramPageFrame(
            child: ChatSessionGate(
              coordinator: controller,
              child: AuthenticatedChatWorkspace(
                key: ObjectKey(resources),
                resources: resources,
                organizationName: controller.organization?.name ?? 'TimeFit AX',
                onSignOut: controller.signOut,
                accountDeletionAction: accountDeletionAction,
              ),
            ),
          );
        }
        if (!controller.hasVerifiedIdentity) {
          return AuthenticatedAccountEntry(controller: controller);
        }
        return AuthenticatedAccountAccess(
          controller: controller,
          accountDeletionAction: accountDeletionAction,
        );
      },
    ),
  );
}
