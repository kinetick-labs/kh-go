// 「分享插件」 — a plugin as a link, a QR code, a picture card (when the market
// knows it) or plain text. Entry points for the plugin pages:
// [shareMarketPlugin] (a market entry) and [shareInstalledPlugin] (an
// installed bundle). The card's page is the share panel's 「图片」.

import 'dart:async';

import 'package:kh_client/kh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../share_code/plugin_share.dart';
import '../../share_code/share_models.dart';
import '../../share_code/share_net.dart';
import '../common/app_sheet.dart';
import '../common/list_page_row.dart';
import '../common/sheet_navigator.dart';
import '../plugins/plugin_widgets.dart' show PluginAvatar;
import 'share_code_panel.dart';
import 'share_code_widgets.dart';

/// 「分享插件」 from an installed bundle (local installs can't be shared).
Future<void> shareInstalledPlugin(BuildContext context, PluginBundle bundle) {
  final shared = sharedPluginFromBundle(bundle, locale: context.l10n.localeName);
  if (shared == null) return _cannotShare(context);
  return showSharePluginSheet(context, plugin: shared, icon: bundle.meta?.icon);
}

Future<void> _cannotShare(BuildContext context) async {
  final l10n = context.l10n;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(l10n.pluginsLocalPluginUnshareable)));
}

Future<void> showSharePluginSheet(
  BuildContext context, {
  required SharedPlugin plugin,
  String? icon,
  String? webLink,
}) => showAppSheet<void>(
  context,
  dismissal: SheetDismissal.drag,
  isScrollControlled: true,
  builder: (_) => SheetNavigator(
    root: (_) => PluginShareSheet(plugin: plugin, icon: icon, webLink: webLink),
  ),
);

/// Source line of a shared plugin: `npm`, `GitHub · acme/notes`, `gitee.com`.
String pluginSourceText(SharedPlugin p, {String? publisher, L10n? l10n}) => switch (p.source) {
  PluginSourceKind.npm => publisher == null ? 'npm' : 'npm · $publisher',
  PluginSourceKind.github => 'GitHub · ${p.repository ?? p.name}',
  PluginSourceKind.git => p.repository ?? 'Git',
  PluginSourceKind.official => (l10n ?? appL10n).pluginsDshOfficial,
};

class PluginShareSheet extends ConsumerStatefulWidget {
  const PluginShareSheet({super.key, required this.plugin, this.icon, this.webLink});

  final SharedPlugin plugin;
  final String? icon;

  /// The official market's page, in place of the share code's link.
  final String? webLink;

  @override
  ConsumerState<PluginShareSheet> createState() => _PluginShareSheetState();
}

class _PluginShareSheetState extends ConsumerState<PluginShareSheet> {
  late SharedPlugin _plugin = widget.plugin;
  late PluginShare _payload = PluginShare(widget.plugin);

  @override
  void initState() {
    super.initState();
    // The registry's integrity makes the link checkable; the link works
    // without it, so nothing waits for this.
    unawaited(
      withNpmFacts(ref.read(shareNetProvider), widget.plugin).then((p) {
        if (mounted && p.integrity != _plugin.integrity) {
          setState(() {
            _plugin = p;
            _payload = PluginShare(p);
          });
        }
      }, onError: (Object _) {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = _plugin;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(l10n.pluginsSharePlugin),
          Padding(
            padding: const EdgeInsets.fromLTRB(kSheetGutter, 4, kSheetGutter, 12),
            child: ShareHero(
              leading: PluginAvatar(name: p.name, title: p.displayTitle, icon: widget.icon, size: 56),
              title: p.displayTitle,
              subtitle: p.author ?? p.summary,
            ),
          ),
          SheetGroup(
            children: [
              ListPageRow(title: l10n.pluginsSource, value: pluginSourceText(p, l10n: l10n)),
              ListPageRow(title: l10n.commonVersion, value: p.version ?? p.gitRef ?? '—'),
            ],
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: kSheetGutter),
            child: ShareCodePanel(
              payload: _payload,
              title: p.displayTitle,
              webLink: widget.webLink,
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
