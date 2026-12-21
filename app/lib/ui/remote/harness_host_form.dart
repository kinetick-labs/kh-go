import 'dart:async';

import 'package:dsh_client/dsh_client.dart' hide SettingsSection;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../feel/feel.dart';
import '../../l10n/l10n.dart';
import '../../remote/harness/harness_login.dart';
import '../../state/connection_state.dart';
import '../../state/harness_hosts_state.dart';
import '../../state/hosts_state.dart';
import '../common/app_dialog.dart';
import '../providers/provider_widgets.dart' show FormFieldBlock, FormFieldGroup;
import '../settings/settings_widgets.dart';
import '../shell/page_frame.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import 'pairing_page.dart' show pairingScannerProvider;

/// Add or edit a Kinetick Harness host reached directly through its own web
/// server. The login link or QR code comes from Kinetick Harness Settings ->
/// Remote connection; no relay or external account is involved.
class HarnessHostFormPage extends ConsumerStatefulWidget {
  const HarnessHostFormPage({super.key, this.existing});

  final HarnessHostConfig? existing;

  static Route<void> route({HarnessHostConfig? existing}) => MaterialPageRoute<void>(
    builder: (_) => HarnessHostFormPage(existing: existing),
  );

  @override
  ConsumerState<HarnessHostFormPage> createState() => _HarnessHostFormPageState();
}

class _HarnessHostFormPageState extends ConsumerState<HarnessHostFormPage> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _login = TextEditingController();

  bool _saving = false;
  bool _deleting = false;
  String? _formError;
  String? _urlError;
  String? _loginError;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _name.text = existing.name;
      _url.text = existing.url;
    }
    _url.addListener(_clearUrlError);
    _login.addListener(_clearLoginError);
  }

  void _clearUrlError() {
    if (_urlError != null) setState(() => _urlError = null);
  }

  void _clearLoginError() {
    if (_loginError != null) setState(() => _loginError = null);
  }

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _login.dispose();
    super.dispose();
  }

  Future<String?> _scanQr(BuildContext context) async {
    final l10n = context.l10n;
    final scanner = ref.read(pairingScannerProvider);
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.remoteHarnessScan, style: Theme.of(sheet).textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(
                l10n.remoteHarnessLoginHelp,
                style: Theme.of(sheet).textTheme.bodySmall?.copyWith(
                  color: Theme.of(sheet).colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: ClipRSuperellipse(
                      borderRadius: AppShape.radiusLg,
                      child: scanner(sheet, (code) => Navigator.of(sheet).pop(code)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _scan() async {
    final code = await _scanQr(context);
    if (!mounted || code == null || code.trim().isEmpty) return;
    setState(() {
      _login.text = code.trim();
      _loginError = null;
      _formError = null;
    });
  }

  Future<void> _verify({required Uri baseUri, required DshCookie cookie}) async {
    final verifier = ref.read(harnessVerifierProvider);
    if (verifier != null) {
      await verifier(baseUri: baseUri, cookie: cookie);
      return;
    }
    final client = await DshClient.connect(
      baseUri: baseUri,
      cookie: cookie,
      readyTimeout: const Duration(seconds: 15),
    );
    await client.close().catchError((_) {});
  }

  Future<void> _save() async {
    if (_saving) return;
    final l10n = context.l10n;
    final urlText = _url.text.trim();
    final loginText = _login.text.trim();
    final existing = widget.existing;

    if (loginText.isEmpty && existing == null) {
      setState(() => _loginError = l10n.remoteHarnessLoginRequired);
      return;
    }
    if (urlText.isEmpty && !loginText.contains('://')) {
      setState(() => _urlError = l10n.remoteHarnessUrlInvalid);
      return;
    }

    setState(() {
      _saving = true;
      _formError = null;
      _urlError = null;
      _loginError = null;
    });

    try {
      final Uri baseUri;
      DshCookie? cookie;
      if (loginText.isEmpty) {
        baseUri = normalizeHarnessAddress(urlText);
        if (baseUri.toString() != existing!.url) {
          setState(() {
            _saving = false;
            _loginError = l10n.remoteHarnessLoginRequired;
          });
          return;
        }
      } else {
        final result = await exchangeHarnessLogin(
          link: loginText,
          address: urlText.isEmpty ? null : urlText,
        );
        baseUri = result.baseUri;
        cookie = result.cookie;
        await _verify(baseUri: baseUri, cookie: cookie);
      }
      if (!mounted) return;
      final id = existing?.id ?? harnessHostIdFor(baseUri);
      final name = _name.text.trim();
      final config = HarnessHostConfig(
        id: id,
        name: name.isEmpty ? baseUri.host : name,
        url: baseUri.toString(),
      );
      await ref.read(harnessHostsProvider.notifier).save(config, cookie: cookie);
      if (!mounted) return;
      ref.read(activeHostProvider.notifier).select(HostRef.computer(id));
      Navigator.of(context).pop();
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (e.message.toLowerCase().contains('login')) {
          _loginError = l10n.remoteHarnessLoginRequired;
        } else {
          _urlError = l10n.remoteHarnessUrlInvalid;
        }
        _formError = e.message;
      });
    } on HarnessLoginException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _loginError = l10n.remoteHarnessLoginFailed;
        _formError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _formError = l10n.remoteHarnessUnreachable;
      });
    }
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null || _deleting) return;
    final l10n = context.l10n;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l10n.remoteHarnessDeleteTitle),
        content: Text(l10n.remoteHarnessDeleteBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(l10n.commonCancel)),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: DshColors.of(dialog).danger,
              foregroundColor: DshColors.of(dialog).onDanger,
            ),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    Feel.thud();
    setState(() => _deleting = true);
    try {
      await ref.read(harnessHostsProvider.notifier).remove(existing.id);
      if (!mounted) return;
      final host = HostRef.computer(existing.id);
      unawaited(ref.read(activeHostProvider.notifier).forget((h) => h == host));
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _deleting = false;
        _formError = context.l10n.featuresDeleteFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = DshColors.of(context);
    final mono = AppType.mono(size: 15, color: scheme.onSurface, height: 1.4);
    final editing = _editing;

    return AppPage.list(
      title: editing ? l10n.remoteHarnessEditTitle : l10n.remoteHarnessAddTitle,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsSection(
              footer: Text(l10n.remoteHarnessLoginHelp),
              children: [
                FormFieldGroup(
                  children: [
                    FormFieldBlock(
                      label: l10n.remoteHarnessUrl,
                      error: _urlError,
                      child: TextField(
                        key: const ValueKey('harness-url'),
                        controller: _url,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        style: mono,
                        decoration: InputDecoration(
                          hintText: l10n.remoteHarnessUrlHint,
                          error: _urlError == null ? null : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                    FormFieldBlock(
                      label: l10n.remoteHarnessName,
                      child: TextField(
                        key: const ValueKey('harness-name'),
                        controller: _name,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(hintText: l10n.remoteHostNameHint),
                      ),
                    ),
                    FormFieldBlock(
                      label: l10n.remoteHarnessLogin,
                      error: _loginError,
                      helper: editing ? l10n.remoteHarnessLoginHelp : null,
                      trailing: TextButton.icon(
                        key: const ValueKey('harness-scan'),
                        onPressed: _saving ? null : _scan,
                        icon: const Icon(AppIcons.qrCode, size: 18),
                        label: Text(l10n.remoteHarnessScan),
                      ),
                      child: TextField(
                        key: const ValueKey('harness-login'),
                        controller: _login,
                        autocorrect: false,
                        enableSuggestions: false,
                        enableIMEPersonalizedLearning: false,
                        minLines: 1,
                        maxLines: 3,
                        style: AppType.mono(size: 13, color: scheme.onSurface, height: 1.45),
                        decoration: InputDecoration(
                          hintText: l10n.remoteHarnessLoginHint,
                          error: _loginError == null ? null : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (_formError case final error?)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Text(error, style: theme.textTheme.bodySmall?.copyWith(color: colors.danger)),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: FilledButton(
                key: const ValueKey('harness-save'),
                onPressed: _saving || _deleting ? null : _save,
                child: _saving
                    ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(l10n.commonSave),
              ),
            ),
            if (editing)
              Center(
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: colors.danger),
                  onPressed: _saving || _deleting ? null : _delete,
                  icon: const Icon(AppIcons.delete, size: 19),
                  label: Text(l10n.remoteDeleteHost),
                ),
              ),
            const SizedBox(height: 24),
          ],
        ),
      ],
    );
  }
}
