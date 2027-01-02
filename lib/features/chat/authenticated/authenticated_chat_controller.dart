import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../application/chat_session_coordinator.dart';
import '../infrastructure/production_chat_transport.dart';
import '../presentation/chat_session_gate.dart';
import 'authenticated_chat_backend.dart';
import 'authenticated_chat_resources.dart';
import 'authenticated_chat_store.dart';

typedef AuthenticatedChatApiFactory =
    ProductionChatApi Function(ChatAuthIdentity identity);

enum AccountEntryProgress {
  signingIn,
  preparingWorkspace,
  restoringSession,
  enteringWorkspace,
}

enum SavedSessionIssue { needsSignIn, unavailable }

/// Auth events fence synchronously; cleanup and admission are serialized.
/// A normal app close preserves data. Explicit logout drains and purges it.
final class AuthenticatedChatController extends ChangeNotifier
    implements ChatSessionGateCoordinator {
  AuthenticatedChatController({
    required this.backend,
    required this.store,
    required this.apiFactory,
    this.modelConsentPreferences,
  });
  final AuthenticatedChatBackend backend;
  final AuthenticatedChatStore store;
  final AuthenticatedChatApiFactory apiFactory;
  final SharedPreferences? modelConsentPreferences;
  final _local = LocalChatSessionCoordinator();
  StreamSubscription<ChatAuthChange>? _authChanges;
  Future<void> _serial = Future<void>.value();
  ChatAuthIdentity? identity;
  List<ChatOrganization> organizations = const [];
  ChatOrganization? organization;
  AuthenticatedChatResources? resources;
  ChatAccountSetup? accountSetup;
  String? errorCode;
  bool busy = false;
  bool _closed = false;
  bool _signingOut = false;
  bool _foreground = true;
  Future<void>? _closing;
  int _epoch = 0;
  String? _observedBinding;
  int _bindingRevision = 0;
  AccountEntryProgress? _entryProgress;
  SavedSessionIssue? _savedSessionIssue;
  ChatOrganization? _modelConsentOrganization;

  AccountEntryProgress? get entryProgress => _entryProgress;
  SavedSessionIssue? get savedSessionIssue => _savedSessionIssue;

  bool get hasVerifiedIdentity =>
      identity != null && backend.currentBinding == identity?.binding;

  bool get needsModelConsent => _modelConsentOrganization != null;

  String _modelConsentKey(ChatAuthIdentity current) =>
      'timefit.ax.openai-consent.v1.${current.storageKey}';

  @override
  LocalChatSessionState get state => _local.cleanupPending
      ? LocalChatSessionState.cleanupPending
      : resources?.usable == true
      ? LocalChatSessionState.active
      : LocalChatSessionState.idle;

  void start() {
    _observedBinding = backend.currentBinding;
    _authChanges = backend.changes.listen(
      _onAuthChanged,
      onError: (Object _, StackTrace __) {
        final changed = _observeBinding();
        // Entry awaits its own credential and verification calls. A background
        // refresh error is not their result. Binding changes still fence above.
        if (_entryProgress != null) return;
        if (!changed) _fence();
        errorCode = 'auth_refresh_failed';
        _notify();
      },
    );
    if (_observedBinding == null) {
      unawaited(refresh());
    } else {
      unawaited(restoreSession());
    }
  }

  void _onAuthChanged(ChatAuthChange change) {
    final changed = _observeBinding();
    if (_entryProgress != null || _signingOut) return;
    if (change == ChatAuthChange.sessionExpired && _observedBinding == null) {
      _savedSessionIssue = SavedSessionIssue.needsSignIn;
      _notify();
    }
    if (!changed && change != ChatAuthChange.revalidate) return;
    if (_observedBinding != null && !hasVerifiedIdentity) {
      unawaited(restoreSession());
    } else {
      unawaited(refresh());
    }
  }

  bool _observeBinding() {
    final binding = backend.currentBinding;
    if (binding == _observedBinding) return false;
    _observedBinding = binding;
    _bindingRevision++;
    accountSetup = null;
    _modelConsentOrganization = null;
    _fence();
    if (_entryProgress == AccountEntryProgress.enteringWorkspace) {
      // Consent belongs to the previous binding. Verify the replacement
      // separately without applying that consent to a different session.
      unawaited(refresh());
    }
    return true;
  }

  void _notify() {
    if (!_closed) notifyListeners();
  }

  void _fence() {
    _epoch++;
    resources?.fence();
    _notify();
  }

  Future<String?> _enqueue(Future<void> Function() action) {
    final next = _serial.then((_) async {
      if (_closed) return null;
      busy = true;
      errorCode = null;
      _notify();
      try {
        await action();
      } on Object catch (error) {
        if (error is AuthenticatedChatFailure &&
            {
              'chat_authority_invalid',
              'auth_required',
              'auth_session_changed',
            }.contains(error.code)) {
          _fence();
          try {
            await _dropResources();
            if (error.code != 'chat_authority_invalid') {
              final previous = identity;
              if (previous != null) await store.purgeIdentity(previous);
              identity = null;
              organizations = const [];
              organization = null;
              accountSetup = null;
            }
          } on Object {
            /* Retry remains blocked. */
          }
        }
        // No backend exception, token, prompt, or user data reaches a log/UI.
        errorCode = _local.cleanupPending
            ? 'local_cleanup_pending'
            : switch (error) {
                AuthenticatedChatFailure(:final code)
                    when const {
                      'invalid_credentials',
                      'email_not_confirmed',
                      'account_rate_limited',
                      'sign_in_failed',
                      'account_exists',
                      'registration_input_invalid',
                      'registration_failed',
                      'invitation_failed',
                      'chat_authority_invalid',
                    }.contains(code) =>
                  code,
                _ => 'chat_setup_failed',
              };
      } finally {
        busy = false;
        _notify();
      }
      return errorCode;
    });
    _serial = next;
    return next;
  }

  Future<String?> signIn(String email, String password) async {
    var verified = false;
    final result = await _enter(AccountEntryProgress.signingIn, () async {
      await backend.signIn(email, password);
      _entryProgress = AccountEntryProgress.preparingWorkspace;
      _notify();
      try {
        await _refreshEntry();
      } finally {
        verified = hasVerifiedIdentity;
      }
      if (!verified) {
        throw const AuthenticatedChatFailure('sign_in_failed');
      }
    });
    // Subsequent workspace or onboarding state belongs to the access screen.
    return verified ? null : result;
  }

  Future<void> restoreSession() =>
      _enter(AccountEntryProgress.restoringSession, () async {
        try {
          await _refreshEntry();
        } on Object catch (error) {
          if (!hasVerifiedIdentity) {
            _savedSessionIssue =
                backend.currentBinding == null ||
                    error is AuthenticatedChatFailure &&
                        error.code == 'auth_required'
                ? SavedSessionIssue.needsSignIn
                : SavedSessionIssue.unavailable;
          }
          rethrow;
        }
        if (!hasVerifiedIdentity) {
          _savedSessionIssue = backend.currentBinding == null
              ? SavedSessionIssue.needsSignIn
              : SavedSessionIssue.unavailable;
        }
      });

  Future<String?> _enter(
    AccountEntryProgress progress,
    Future<void> Function() action,
  ) async {
    if (_closed || _entryProgress != null) return null;
    _savedSessionIssue = null;
    _entryProgress = progress;
    _notify();
    try {
      return await _enqueue(action);
    } finally {
      _entryProgress = null;
      _notify();
    }
  }

  Future<void> _refreshEntry() async {
    // The SDK installs the binding before its signed-in event is delivered.
    // Observe it before verification so a delayed echo cannot fence this work.
    _observeBinding();
    int revision;
    do {
      revision = _bindingRevision;
      try {
        await _refresh();
      } on AuthenticatedChatFailure catch (error) {
        _observeBinding();
        final obsoleteCheck =
            error.code == 'auth_session_changed' ||
            (error.code == 'auth_required' && _observedBinding != null);
        if (!obsoleteCheck || revision == _bindingRevision) rethrow;
      }
      _observeBinding();
    } while (!_closed && !_signingOut && revision != _bindingRevision);
  }

  Future<bool> register(ChatRegistration registration) async {
    var registered = false;
    await _enqueue(() async {
      if (backend.currentBinding != null || _signingOut) return;
      await backend.register(registration);
      registered = true;
    });
    return registered;
  }

  Future<void> acceptInvitation() => _enqueue(() async {
    final current = identity;
    final invite = accountSetup?.invite;
    if (current == null || invite == null || !hasVerifiedIdentity) return;
    try {
      await backend.acceptInvitation(current, invite.id);
    } on AuthenticatedChatFailure {
      rethrow;
    } on Object {
      throw const AuthenticatedChatFailure('invitation_failed');
    }
    await _refresh();
  });

  Future<void> refresh() => _enqueue(_refresh);

  Future<void> _refresh() async {
    if (_signingOut) return;
    final previous = identity;
    if (previous != null && backend.currentBinding != previous.binding) {
      _fence();
      await _dropResources();
      await store.purgeIdentity(previous);
      identity = null;
      organization = null;
      organizations = const [];
      accountSetup = null;
    }
    final epoch = _epoch;
    final verified = await backend.verifyIdentity();
    if (_closed || epoch != _epoch) return;
    if (verified == null) return;
    if (backend.currentBinding != verified.binding) return;
    identity = verified;
    final list = await backend.organizations(verified);
    if (!_current(verified, epoch)) return;
    organizations = list;
    final selected =
        organization?.id ?? await store.selectedOrganization(verified);
    if (!_current(verified, epoch)) return;
    ChatOrganization? target;
    for (final item in list) {
      if (item.id == selected) target = item;
    }
    if (target == null && list.length == 1) target = list.single;
    if (target == null) {
      _modelConsentOrganization = null;
      if (resources != null) {
        _fence();
        await _dropResources();
      }
      organization = null;
      if (list.isEmpty) {
        accountSetup = null;
        final setupEpoch = _epoch;
        final setup = await backend.accountSetup(verified);
        if (!_current(verified, setupEpoch)) return;
        accountSetup = setup;
        errorCode = 'no_active_membership';
      }
      return;
    }
    accountSetup = null;
    await _open(verified, target);
  }

  bool _current(ChatAuthIdentity value, int epoch) =>
      !_closed &&
      !_signingOut &&
      epoch == _epoch &&
      backend.currentBinding == value.binding;

  Future<void> selectOrganization(ChatOrganization value) => _enqueue(() async {
    final current = identity;
    if (current == null || !organizations.any((item) => item.id == value.id))
      return;
    if (organization?.id != value.id && resources != null) {
      _fence();
      await _dropResources();
    }
    await _open(current, value);
  });

  Future<void> allowModelSharing() async {
    if (!hasVerifiedIdentity || _modelConsentOrganization == null) return;
    await _enter(AccountEntryProgress.enteringWorkspace, () async {
      final current = identity;
      final selected = _modelConsentOrganization;
      final preferences = modelConsentPreferences;
      final epoch = _epoch;
      if (current == null ||
          selected == null ||
          preferences == null ||
          !_current(current, epoch)) {
        return;
      }
      if (!await preferences.setBool(_modelConsentKey(current), true)) {
        throw const AuthenticatedChatFailure('model_consent_save_failed');
      }
      if (_current(current, epoch)) await _open(current, selected);
    });
  }

  Future<void> _open(
    ChatAuthIdentity current,
    ChatOrganization selected,
  ) async {
    final epoch = _epoch;
    if (modelConsentPreferences case final preferences?) {
      final allowed = preferences.getBool(_modelConsentKey(current));
      _modelConsentOrganization = allowed == true ? null : selected;
      if (allowed != true) return;
    }
    final conversation = await store.conversation(current, selected.id);
    if (!_current(current, epoch)) return;
    final grant = await backend.openConversation(
      current,
      selected,
      conversation,
    );
    if (!_current(current, epoch)) return;
    final previous = resources;
    if (previous?.grant.fence == grant.fence && previous!.usable) {
      await previous.reconnect();
      return;
    }
    if (previous != null) {
      _fence();
      await _dropResources();
    }
    if (_closed || backend.currentBinding != current.binding) return;
    final admittedEpoch = _epoch;
    final directory = store.namespace(current, grant);
    AuthenticatedChatResources? opened;
    final local = _local.openSession(
      namespace: directory.path,
      stopLifecycleAndOutbox: () async {
        await opened?.closePreservingData();
      },
      purgeLocalData: () => store.purgeNamespace(current, grant),
    );
    try {
      opened = await AuthenticatedChatResources.open(
        directory: directory,
        session: local.repository,
        grant: grant,
        api: apiFactory(current),
        isCurrentSession: () => _current(current, admittedEpoch),
        isAppForeground: () => _foreground,
        onAuthorityChanged: () {
          unawaited(refresh());
        },
      );
      if (!_current(current, admittedEpoch)) {
        if (_closed) {
          await opened.closePreservingData();
        } else {
          await _local.logout();
        }
        return;
      }
      resources = opened;
      opened.setForeground(_foreground);
      organization = selected;
      await store.selectOrganization(current, selected.id);
      _notify();
      await opened.start();
    } on Object {
      if (_local.state == LocalChatSessionState.active) await _local.logout();
      resources = null;
      rethrow;
    }
  }

  Future<void> _dropResources() async {
    if (_local.cleanupPending) {
      await _local.retryCleanup();
    } else {
      await _local.logout();
    }
    resources = null;
  }

  Future<void> signOut() {
    _signingOut = true;
    _fence();
    return _enqueue(() async {
      final previous = identity;
      await _dropResources();
      if (previous != null) await store.purgeIdentity(previous);
      // If sign-out fails, keep admission blocked until explicit retry.
      await backend.signOut();
      identity = null;
      organization = null;
      organizations = const [];
      accountSetup = null;
      _signingOut = false;
    });
  }

  @override
  Future<void> retryCleanup() => _enqueue(() async {
    await _local.retryCleanup();
    resources = null;
    if (_signingOut) {
      final previous = identity;
      if (previous != null) await store.purgeIdentity(previous);
      await backend.signOut();
      identity = null;
      accountSetup = null;
      _signingOut = false;
    }
    await _refresh();
  });

  void setForeground(bool foreground) {
    _foreground = foreground;
    if (!foreground) resources?.setForeground(false);
    if (foreground) {
      unawaited(
        refresh().then((_) {
          if (_foreground && !_closed) resources?.setForeground(true);
        }),
      );
    }
  }

  Future<void> closePreservingData() => _closing ??= _closePreservingData();

  Future<void> _closePreservingData() async {
    _closed = true;
    _fence();
    await _authChanges?.cancel();
    await _serial;
    await resources?.closePreservingData();
    super.dispose();
  }
}
