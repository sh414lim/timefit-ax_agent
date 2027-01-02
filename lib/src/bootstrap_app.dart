import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app/app.dart';
import '../app/bootstrap.dart';
import '../app/dev_chat_shell.dart';
import '../features/chat/authenticated/authenticated_chat_app.dart';
import 'app_environment.dart';

void runTimeFitBootstrap(AppEnvironment environment) {
  const authenticatedChat = bool.fromEnvironment(
    'TIMEFIT_AX_AUTHENTICATED_CHAT',
  );
  if (!environment.isRunnable ||
      (environment == AppEnvironment.production &&
          (!kReleaseMode ||
              defaultTargetPlatform != TargetPlatform.iOS ||
              !authenticatedChat))) {
    throw StateError('production_configuration_unavailable');
  }

  if (authenticatedChat) {
    if (environment == AppEnvironment.dev && !kDebugMode) {
      throw StateError('authenticated_chat_debug_opt_in_required');
    }
    unawaited(runAuthenticatedChatApp(environment));
    return;
  }

  runTimeFitApp(environment);
}

class TimeFitBootstrapApp extends StatelessWidget {
  const TimeFitBootstrapApp({
    required this.environment,
    this.devDatabaseFactory = openDevChatDatabase,
    this.devAttachmentRootFactory = openDevAttachmentRoot,
    this.devDisposalObserver,
    this.stagingDisposalObserver,
    super.key,
  });

  final AppEnvironment environment;
  final DevChatDatabaseFactory devDatabaseFactory;
  final DevAttachmentRootFactory devAttachmentRootFactory;
  final DevChatDisposalObserver? devDisposalObserver;
  final DevChatDisposalObserver? stagingDisposalObserver;

  @override
  Widget build(BuildContext context) {
    return TimeFitApp(
      environment: environment,
      devDatabaseFactory: devDatabaseFactory,
      devAttachmentRootFactory: devAttachmentRootFactory,
      devDisposalObserver: devDisposalObserver,
      stagingDisposalObserver: stagingDisposalObserver,
    );
  }
}
