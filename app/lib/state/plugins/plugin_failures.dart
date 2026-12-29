part of '../plugins_state.dart';

// ── Failures ─────────────────────────────────────────────────────────────────

enum PluginFailureKind {
  network,
  timeout,
  pnpmMissing,
  notFound,
  noMatchingVersion,
  tooNew,
  incompatible,
  diskFull,
  permission,
  integrity,

  /// The registry's version isn't the one the official market checked.
  mismatch,
  buildBlocked,
  alreadyInstalled,
  notBundle,
  inUse,
  readOnly,
  cancelled,
  unsupported,
  connection,
  resultUnknown,
  unknown,
}

/// A failed plugin operation in plain Chinese.
class PluginFailure {
  const PluginFailure(this.kind, this.title, this.message, {this.detail, this.pendingBuilds = const []});

  final PluginFailureKind kind;
  final String title;
  final String message;

  /// pnpm / Host diagnostic for the expandable detail.
  final String? detail;

  /// Packages whose build scripts pnpm blocked (offer an explicit approval).
  final List<String> pendingBuilds;

  bool get canApproveBuilds => kind == PluginFailureKind.buildBlocked && pendingBuilds.isNotEmpty;

  bool get retryable => switch (kind) {
    PluginFailureKind.network ||
    PluginFailureKind.timeout ||
    PluginFailureKind.integrity ||
    PluginFailureKind.connection ||
    PluginFailureKind.unknown ||
    PluginFailureKind.noMatchingVersion => true,
    _ => false,
  };
}

String _registryName(String? registry, L10n l10n) {
  if (registry == null) return l10n.stateRegistryDefault;
  final host = Uri.tryParse(registry)?.host ?? registry;
  return switch (host) {
    'registry.npmjs.org' => l10n.stateRegistryNpm,
    'registry.npmmirror.com' => l10n.stateRegistryMirror,
    _ => host,
  };
}

String _requirementText(List<PluginIncompatibility> incompatible, L10n l10n) {
  if (incompatible.isEmpty) return l10n.statePluginIncompatible;
  final first = incompatible.first;
  final wanted = first.requirements['engines.dsh'] ?? first.requirements.values.firstOrNull;
  if (wanted == null) return l10n.statePluginRuntimeIncompatible(first.runtimeVersion);
  return l10n.statePluginRequiredVersion(wanted, first.runtimeVersion);
}

PluginFailure _installRefusedFailure(L10n l10n) =>
    PluginFailure(PluginFailureKind.unsupported, l10n.marketInstallRefused, l10n.harmonyPluginRefusedHint);

/// Maps a failed (or cancelled) [result] to user copy. [published] is the
/// version's index publish time, used to explain pnpm's 24-hour cooldown.
PluginFailure describeOperationFailure(
  PluginOperationResult result, {
  required bool isLocal,
  L10n? localeL10n,
  DateTime? published,
  DateTime? now,
}) {
  final l10n = localeL10n ?? appL10n;
  final run = result.packageResult;
  final detail = [?result.error?.diagnostic, if (run != null && run.output.trim().isNotEmpty) run.output].join('\n\n');
  final d = detail.isEmpty ? null : detail;
  // The engine refused before doing anything: its diagnostic isn't a message.
  if (d != null && d.contains('OHOS_PLUGIN_INSTALL_UNAVAILABLE')) return _installRefusedFailure(l10n);
  if (result.application == PluginApplication.cancelled) {
    // The host stopped an operation that had already started, so it may have
    // written something. Only a job cancelled before it ran (the queue's
    // describeCancelled) can promise that nothing changed.
    return PluginFailure(
      PluginFailureKind.cancelled,
      l10n.statePluginInstallCancelled,
      l10n.statePluginOperationIncomplete,
    );
  }
  final incompatible = [...?result.error?.incompatible, ...?run?.incompatible];
  if (result.error?.code == 'incompatible-version' || incompatible.isNotEmpty) {
    return PluginFailure(
      PluginFailureKind.incompatible,
      l10n.statePluginIncompatibleTitle,
      _requirementText(incompatible, l10n),
      detail: d,
    );
  }
  switch (run?.kind) {
    case 'network':
      final spec = result.failedAt == 'spec-host';
      final asked = result.registries.map((r) => _registryName(r, l10n)).toSet().join(l10n.stateListSeparator);
      return PluginFailure(
        PluginFailureKind.network,
        l10n.statePluginNetworkFailed,
        spec
            ? l10n.statePluginSourceUnreachable
            : (asked.isEmpty
                  ? l10n.statePluginRegistryUnreachable
                  : l10n.statePluginNamedRegistryUnreachable(asked)),
        detail: d,
      );
    case 'timeout':
      return PluginFailure(
        PluginFailureKind.timeout,
        l10n.statePluginDownloadTimeout,
        l10n.statePluginRegistryUnavailable,
        detail: d,
      );
    case 'pnpm-missing':
      return PluginFailure(
        PluginFailureKind.pnpmMissing,
        l10n.statePluginPnpmMissing,
        isLocal ? l10n.statePluginPhonePnpmMissing : l10n.statePluginHostPnpmMissing,
        detail: [?d, if (!isLocal) 'npm install -g pnpm'].join('\n\n'),
      );
    case 'not-found':
      return PluginFailure(
        PluginFailureKind.notFound,
        l10n.statePluginNotFound,
        l10n.statePluginPackageMissing,
        detail: d,
      );
    case 'no-matching-version':
      final reference = now ?? DateTime.now();
      if (published != null && reference.difference(published) < const Duration(hours: 24)) {
        return PluginFailure(
          PluginFailureKind.tooNew,
          l10n.statePluginTooNew,
          l10n.statePluginWaitForRelease,
          detail: d,
        );
      }
      return PluginFailure(
        PluginFailureKind.noMatchingVersion,
        l10n.statePluginVersionMissing,
        l10n.statePluginRegistryVersionMissing,
        detail: d,
      );
    case 'disk-full':
      return PluginFailure(
        PluginFailureKind.diskFull,
        l10n.commonStorageFull,
        l10n.stateDeviceStorageFull,
        detail: d,
      );
    case 'permission':
      return PluginFailure(
        PluginFailureKind.permission,
        l10n.statePluginNoWritePermission,
        l10n.statePluginConfigReadOnly,
        detail: d,
      );
    case 'integrity':
      return PluginFailure(
        PluginFailureKind.integrity,
        l10n.statePluginIntegrityFailed,
        l10n.statePluginDownloadIncomplete,
        detail: d,
      );
    case 'build-blocked':
      final builds = result.pendingBuilds;
      return PluginFailure(
        PluginFailureKind.buildBlocked,
        l10n.statePluginBuildScripts,
        builds.isEmpty
            ? l10n.statePluginBuildApproval
            : l10n.statePluginBuildsPending(builds.join(l10n.stateListSeparator)),
        detail: d,
        pendingBuilds: builds,
      );
  }
  switch (result.error?.code) {
    case 'already-installed':
      return PluginFailure(
        PluginFailureKind.alreadyInstalled,
        l10n.statePluginAlreadyInstalled,
        l10n.statePluginUninstallFirst,
      );
    case 'not-bundle':
    case 'ambiguous-install':
      return PluginFailure(
        PluginFailureKind.notBundle,
        l10n.statePluginInvalid,
        l10n.statePluginNoEntry,
        detail: d,
      );
    case 'bundle-in-use':
      return PluginFailure(
        PluginFailureKind.inUse,
        l10n.statePluginInUse,
        l10n.statePluginHasDependents,
        detail: d,
      );
    case 'not-removable':
    case 'management-required':
    case 'unaddressable':
    case 'stop-profile':
      return PluginFailure(
        PluginFailureKind.readOnly,
        l10n.statePluginManagedElsewhere,
        l10n.statePluginEngineManaged,
        detail: d,
      );
    case 'stale-approval':
      return PluginFailure(
        PluginFailureKind.buildBlocked,
        l10n.statePluginAuthorizationExpired,
        l10n.statePluginBuildChanged,
        detail: d,
      );
    case 'invalid-spec':
      return PluginFailure(
        PluginFailureKind.notFound,
        l10n.statePluginInvalidAddress,
        l10n.statePluginCatalogInvalidAddress,
        detail: d,
      );
  }
  if (result.pendingBuilds.isNotEmpty) {
    return PluginFailure(
      PluginFailureKind.buildBlocked,
      l10n.statePluginBuildScripts,
      l10n.statePluginBuildsPending(result.pendingBuilds.join(l10n.stateListSeparator)),
      detail: d,
      pendingBuilds: result.pendingBuilds,
    );
  }
  return PluginFailure(
    PluginFailureKind.unknown,
    l10n.statePluginOperationIncomplete,
    l10n.commonFailedTryAgain,
    detail: d,
  );
}

/// Maps an exception from a plugin call to user copy.
PluginFailure describePluginError(Object error, {L10n? localeL10n}) {
  final l10n = localeL10n ?? appL10n;
  switch (error) {
    case DshRemoteException(code: 'METHOD_NOT_ALLOWED'):
      return PluginFailure(
        PluginFailureKind.unsupported,
        l10n.statePluginRemoteForbidden,
        l10n.statePluginRelayToggleOnly,
      );
    case DshRemoteException(:final code, :final message) when code.startsWith('gateway/'):
      return PluginFailure(
        PluginFailureKind.unsupported,
        l10n.statePluginManagementUnsupported,
        l10n.statePluginEngineUnsupported,
        detail: '$code: $message',
      );
    case DshRemoteException(:final code, :final message):
      return PluginFailure(
        PluginFailureKind.unknown,
        l10n.statePluginOperationIncomplete,
        l10n.commonFailedTryAgain,
        detail: '$code: $message',
      );
    case DshHttpException(statusCode: 404):
      return PluginFailure(
        PluginFailureKind.unsupported,
        l10n.statePluginManagementUnsupported,
        l10n.statePluginEngineUnsupported,
      );
    case _InstallResultUnknown():
      return PluginFailure(
        PluginFailureKind.resultUnknown,
        l10n.statePluginResultMissing,
        l10n.statePluginResultPending,
      );
    case _ when engineUnreachable(error):
      return PluginFailure(
        PluginFailureKind.connection,
        l10n.statePluginDisconnected,
        l10n.commonEngineUnreachable,
        detail: '$error',
      );
    default:
      return PluginFailure(
        PluginFailureKind.unknown,
        l10n.statePluginOperationIncomplete,
        l10n.commonFailedTryAgain,
        detail: '$error',
      );
  }
}

class _InstallResultUnknown implements Exception {
  const _InstallResultUnknown();
}
