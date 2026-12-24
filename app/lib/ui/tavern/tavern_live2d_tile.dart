// 「Live2D 形象」 on a character's page: import a model for her (a model's
// folder zipped), replace it, or take it away. The visual novel layout draws
// her with it (tavern_vn_view.dart).

import 'dart:async';
import 'dart:io';

import 'package:dsh_tavern/dsh_tavern.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../tavern/live2d_pack.dart';
import '../../feel/feel.dart';
import '../../l10n/l10n.dart';
import '../../tavern/tavern_live2d.dart';
import '../features/feature_kit.dart' show QuietSpinner;
import '../settings/settings_widgets.dart';
import '../theme/app_icons.dart';
import 'tavern_widgets.dart' show showTavernActions;

class TavernLive2dTile extends ConsumerStatefulWidget {
  const TavernLive2dTile({super.key, required this.character});

  final TavernCharacter character;

  @override
  ConsumerState<TavernLive2dTile> createState() => _TavernLive2dTileState();
}

class _TavernLive2dTileState extends ConsumerState<TavernLive2dTile> {
  bool _busy = false;

  String get _id => widget.character.id;

  Future<void> _import() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final zip = await ref.read(tavernLive2dPickerProvider)();
    if (zip == null || !mounted) return;
    setState(() => _busy = true);
    String? said;
    try {
      final store = await tavernLive2dStore(
        ref.read(tavernLive2dRootProvider),
        _id,
        expectedRuntime: ref.read(tavernLive2dRuntimeProvider),
      );
      await installTavernLive2d(
        store,
        zip.path,
        bundled: ref.read(tavernBundledPackProvider),
      );
      said = l10n.tavernLive2dImported;
    } on Live2dPackException catch (error) {
      said = switch (error.problem) {
        Live2dPackProblem.noRuntime => l10n.tavernLive2dNoRuntime,
        Live2dPackProblem.runtimeMismatch => l10n.tavernPackRuntimeMismatch,
        Live2dPackProblem.noModel => l10n.tavernPackNoModel,
        Live2dPackProblem.legacyModel => l10n.tavernPackLegacyModel,
        Live2dPackProblem.forbiddenFile || Live2dPackProblem.unsafePath => l10n.tavernPackUnsafe,
        Live2dPackProblem.tooLarge => l10n.tavernPackTooLarge,
        Live2dPackProblem.storage => l10n.tavernPackStorage,
        Live2dPackProblem.notAPack => l10n.tavernPackBroken,
      };
    } on Object {
      said = l10n.tavernPackStorage;
    } finally {
      unawaited(zip.delete().then<void>((_) {}, onError: (Object _) {}));
      ref.invalidate(tavernLive2dProvider(_id));
      if (mounted) setState(() => _busy = false);
    }
    // In place of an earlier one: what it said is out of date.
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(said)));
  }

  Future<void> _remove(Live2dPackStore store) async {
    Feel.thud();
    setState(() => _busy = true);
    try {
      await removeTavernLive2d(store);
    } on FileSystemException {
      // Whatever stayed goes with the next import or the character.
    } finally {
      ref.invalidate(tavernLive2dProvider(_id));
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final store = ref.watch(tavernLive2dProvider(_id)).value;
    return SettingsTile(
      key: const ValueKey('tavern-live2d'),
      title: l10n.tavernLive2d,
      subtitle: l10n.tavernLive2dSubtitle,
      value: _busy
          ? const SizedBox.square(dimension: 18, child: QuietSpinner())
          : Text(store == null ? l10n.tavernLive2dNone : l10n.tavernLive2dSet),
      onTap: _busy
          ? null
          : store == null
          ? () => unawaited(_import())
          : () => unawaited(
              showTavernActions(context, [
                (AppIcons.refresh, l10n.tavernLive2dReplace, () => unawaited(_import())),
                (AppIcons.delete, l10n.tavernLive2dRemove, () => unawaited(_remove(store))),
              ]),
            ),
    );
  }
}
