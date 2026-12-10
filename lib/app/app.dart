import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/observability/observability_boundary.dart';
import '../features/attachments/application/attachment_picker.dart';
import '../features/attachments/application/dev_local_attachment_observability.dart';
import '../features/attachments/presentation/dev_local_attachment_preview_screen.dart';
import '../src/app_environment.dart';
import 'dev_chat_shell.dart';
import 'router.dart';
import 'theme/app_theme.dart';
import 'widgets/timefit_launch_gate.dart';

class TimeFitApp extends StatefulWidget {
  const TimeFitApp({
    required this.environment,
    this.devDatabaseFactory = openDevChatDatabase,
    this.devAttachmentRootFactory = openDevAttachmentRoot,
    this.devAttachmentPicker,
    this.devPreviewImageRenderer,
    this.devPreviewPdfRenderer,
    this.devAttachmentObservability,
    this.devDisposalObserver,
    this.stagingDisposalObserver,
    this.devChatExperienceEnabled = true,
    this.showLaunchSplash = false,
    this.launchFirstFrameRasterized,
    super.key,
  });

  final AppEnvironment environment;
  final DevChatDatabaseFactory devDatabaseFactory;
  final DevAttachmentRootFactory devAttachmentRootFactory;
  final AttachmentPicker? devAttachmentPicker;
  final DevLocalFileRenderer? devPreviewImageRenderer;
  final DevLocalFileRenderer? devPreviewPdfRenderer;
  final DevLocalAttachmentObservability? devAttachmentObservability;
  final DevChatDisposalObserver? devDisposalObserver;
  final DevChatDisposalObserver? stagingDisposalObserver;
  final bool devChatExperienceEnabled;
  final bool showLaunchSplash;
  final Future<void>? launchFirstFrameRasterized;

  @override
  State<TimeFitApp> createState() => _TimeFitAppState();
}

class _TimeFitAppState extends State<TimeFitApp> {
  static const _axDarkModeKey = 'timefit.ax.dark_mode';

  GoRouter? _router;
  bool _axDarkMode = true;
  bool _axThemeChanged = false;
  late final DevLocalAttachmentObservability _defaultAttachmentObservability =
      _createDefaultAttachmentObservability();

  bool get _usesHologram =>
      widget.environment == AppEnvironment.staging ||
      (widget.environment == AppEnvironment.dev &&
          widget.devChatExperienceEnabled);

  @override
  void initState() {
    super.initState();
    if (widget.environment == AppEnvironment.production) {
      _router = createTimeFitRouter(widget.environment);
    }
    if (_usesHologram) unawaited(_restoreAxTheme());
  }

  Future<void> _restoreAxTheme() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (!mounted || _axThemeChanged) return;
      if (preferences.get(_axDarkModeKey) == false) {
        setState(() => _axDarkMode = false);
      }
    } on PlatformException {
      // Keep the default if local preferences cannot be read.
    } on MissingPluginException {
      // Preferences are optional in engines without the platform plugin.
    }
  }

  void _setAxTheme(bool dark) {
    _axThemeChanged = true;
    setState(() => _axDarkMode = dark);
    unawaited(_saveAxTheme(dark));
  }

  Future<void> _saveAxTheme(bool dark) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_axDarkModeKey, dark);
    } on PlatformException {
      // The selected theme still applies for this session.
    } on MissingPluginException {
      // The selected theme still applies for this session.
    }
  }

  @override
  void dispose() {
    _router?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.environment == AppEnvironment.dev ||
        widget.environment == AppEnvironment.staging) {
      final isDev = widget.environment == AppEnvironment.dev;
      return MaterialApp(
        debugShowCheckedModeBanner: isDev,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: !_usesHologram
            ? ThemeMode.system
            : _axDarkMode
            ? ThemeMode.dark
            : ThemeMode.light,
        title: widget.environment.displayName,
        builder: widget.showLaunchSplash ? _coverLaunch : null,
        home: isDev
            ? DevChatShell(
                key: const ValueKey(AppEnvironment.dev),
                chatExperienceEnabled: widget.devChatExperienceEnabled,
                databaseFactory: widget.devDatabaseFactory,
                attachmentRootFactory: widget.devAttachmentRootFactory,
                attachmentPicker: widget.devAttachmentPicker,
                previewImageRenderer: widget.devPreviewImageRenderer,
                previewPdfRenderer: widget.devPreviewPdfRenderer,
                attachmentObservability:
                    widget.devAttachmentObservability ??
                    _defaultAttachmentObservability,
                disposalObserver: widget.devDisposalObserver,
                onDarkModeChanged: _setAxTheme,
              )
            : DevChatShell.staging(
                key: const ValueKey(AppEnvironment.staging),
                disposalObserver: widget.stagingDisposalObserver,
                onDarkModeChanged: _setAxTheme,
              ),
      );
    }
    return MaterialApp.router(
      debugShowCheckedModeBanner: widget.environment == AppEnvironment.dev,
      routerConfig: _router!,
      builder: widget.showLaunchSplash ? _coverLaunch : null,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      title: widget.environment.displayName,
    );
  }

  Widget _coverLaunch(BuildContext context, Widget? child) => TimeFitLaunchGate(
    firstFrameRasterized: widget.launchFirstFrameRasterized,
    hologram: _usesHologram,
    child: child ?? const SizedBox.shrink(),
  );
}

DevLocalAttachmentObservability _createDefaultAttachmentObservability() {
  final AppLogger logger = AppLogger(
    context: AppLogContext(
      environment: 'local',
      app: 'timefit-native',
      build: '0.1.0+1',
    ),
    sink: const NoOpAppLogSink(),
  );
  return DevLocalAttachmentObservability(
    logger: logger,
    crashReporter: LocalCrashReporter(logger),
  );
}
