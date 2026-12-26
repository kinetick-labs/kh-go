import 'dart:async';
import 'dart:math';

import 'package:kh_client/kh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;

import '../l10n/l10n.dart';
import '../runtime/runtime_state.dart';
import 'android_features.dart';
import 'connection_state.dart';
import 'read_list_cache.dart';
import 'read_list_identity.dart';
import 'runtime_capabilities_state.dart';
import 'engine_error_text.dart';
import 'hosts_state.dart';

part 'plugins/installed_plugins.dart';
part 'plugins/plugin_failures.dart';
part 'plugins/plugin_install_queue.dart';

/// Plugin management for the active host.
///
/// Writes go through `pluginManager/*` (the only write path DSH has, the same
/// on every host).

/// Profile `kh web` runs with; the app starts every host it drives that way.
const pluginProfile = 'web';

/// Install command for hosts the app cannot install on (relay).
String pluginInstallCommand(String spec) => 'dsh plugin --profile $pluginProfile add $spec';
