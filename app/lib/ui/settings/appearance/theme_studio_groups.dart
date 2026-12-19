// The Theme Studio's groups. Each shows the handful of choices most themes need and folds the rest of its part
// of the pack behind "More options", so every field can be reached without the sheet opening as a wall of knobs.

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../common/app_sheet.dart';
import '../../common/capsule_chip.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';
import 'hue_slider.dart';
import 'theme_studio_colors.dart';
import 'theme_studio_controller.dart';
import 'theme_studio_controls.dart';

String _t(String zh, String en) => studioText(zh, en);

String? _blankToNull(String text) => text.trim().isEmpty ? null : text;

abstract class _Group extends StatelessWidget {
  const _Group({super.key, required this.c, required this.open, required this.onToggle});

  final ThemeStudioController c;
  final bool open;
  final VoidCallback onToggle;
}

class StudioInfoGroup extends _Group {
  const StudioInfoGroup({super.key, required super.c, required super.open, required super.onToggle});

  static List<String> _readTags(String text) => [
    for (final tag in text.split(RegExp('[,,, ]')))
      if (tag.trim().isNotEmpty) tag.trim(),
  ];

  @override
  Widget build(BuildContext context) {
    final p = c.pack;
    return StudioGroup(
      id: 'info',
      title: _t('Basic information', 'Basics'),
      open: open,
      onToggle: onToggle,
      basics: [
        StudioField.text(
          key: const ValueKey('theme-studio-name'),
          value: p.name,
          onChanged: c.setName,
          label: _t('Theme name', 'Theme name'),
          hint: _t('e.g. Pine Smoke Paper Ink', 'e.g. Warm Paper'),
        ),
        StudioField.text(
          key: const ValueKey('theme-studio-id'),
          value: p.id,
          onChanged: (text) => c.update(c.pack.copyWith(id: text)),
          label: _t('Theme ID (lowercase letters, numbers, hyphens)', 'Theme ID (lower-case letters, digits, hyphens)'),
          hint: 'warm-paper',
        ),
        StudioField.text(
          key: const ValueKey('theme-studio-description'),
          value: p.description,
          onChanged: (text) => c.update(c.pack.copyWith(description: text)),
          label: _t('One-line description (optional)', 'Summary (optional)'),
        ),
      ],
      more: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: StudioField.text(
                value: p.titleZh ?? '',
                onChanged: (text) => c.setMeta(titleZh: () => _blankToNull(text)),
                label: _t('Chinese name', 'Chinese name'),
                hint: _t('Leave blank to use theme name', 'Defaults to the theme name'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StudioField.text(
                value: p.titleEn ?? '',
                onChanged: (text) => c.setMeta(titleEn: () => _blankToNull(text)),
                label: _t('English name', 'English name'),
                hint: _t('Leave blank to use theme name', 'Defaults to the theme name'),
              ),
            ),
          ],
        ),
        StudioField<List<String>>(
          value: p.tags,
          read: _readTags,
          show: (tags) => tags.join(_t('、', ', ')),
          same: listEquals,
          onChanged: (tags) => c.update(c.pack.copyWith(tags: tags)),
          label: _t('Tags (separated by commas, up to 8)', 'Tags (comma separated, up to 8)'),
        ),
        StudioField.text(
          value: p.author ?? '',
          onChanged: (text) => c.setMeta(author: () => _blankToNull(text)),
          label: _t('Author', 'Author'),
        ),
        StudioField.text(
          value: p.license ?? '',
          onChanged: (text) => c.setMeta(license: () => _blankToNull(text)),
          label: _t('License agreement', 'License'),
          hint: 'CC-BY-4.0',
        ),
        StudioField.text(
          value: p.source ?? '',
          onChanged: (text) => c.setMeta(source: () => _blankToNull(text)),
          label: _t('Source link', 'Source link'),
          hint: 'https://',
        ),
      ],
    );
  }
}

class StudioColorGroup extends _Group {
  const StudioColorGroup({
    super.key,
    required super.c,
    required super.open,
    required super.onToggle,
    required this.previewDark,
  });

  final bool previewDark;

  static const _seeds = <(int, String, String, double)>[
    (0xFFA14732, 'Terracotta', 'Terracotta', 74),
    (0xFF2B6A58, 'Celadon', 'Celadon', 162),
    (0xFF4B67B4, 'Mist blue', 'Mist Blue', 260),
    (0xFF0D736A, 'Matrix cyan', 'Matrix Teal', 192),
    (0xFF9A5B1F, 'Amber', 'Amber', 52),
    (0xFF5F7A55, 'Moss green', 'Moss', 140),
    (0xFF726291, 'Twilight purple', 'Dusk', 295),
    (0xFFB85A7C, 'Falling sakura', 'Sakura', 342),
    (0xFF4E525B, 'Graphite', 'Graphite', 262),
  ];

  /// What [token] looks like in the draft now, set or not.
  Color _now(String token, {bool dark = false}) =>
      studioTokenColor(token, studioThemeOf(c.pack, dark: dark), c.pack) ?? Color(c.pack.palette.seed);

  Future<void> _pick(BuildContext context, Color from, ValueChanged<int> apply, {bool opacity = true}) async {
    final picked = await showStudioColorPicker(context, initial: from, opacity: opacity);
    if (picked != null) apply(picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = c.pack.palette;
    final changed = ThemeColorOverrides.tokenKeys
        .where((key) => palette.light[key] != null || palette.dark[key] != null)
        .length;
    final hue = palette.tintHue;
    return StudioGroup(
      id: 'colors',
      title: _t('Color', 'Colors'),
      open: open,
      onToggle: onToggle,
      basics: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (rgb, zh, en, tint) in _seeds)
              CapsuleChoiceChip(
                label: _t(zh, en),
                selected: palette.seed == rgb,
                onSelected: () => c.setSeed(rgb, tintHue: tint),
              ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: StudioHexField(
                key: const ValueKey('theme-studio-seed-hex'),
                value: palette.seed,
                // The accent cannot be empty: clearing the field leaves it as it was.
                onChanged: (argb) {
                  if (argb != null) c.setSeed(argb);
                },
                label: _t('Custom primary color', 'Custom accent'),
                onPick: () => unawaited(_pick(context, Color(palette.seed), c.setSeed, opacity: false)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StudioHexField(
                key: const ValueKey('theme-studio-bubble-hex'),
                value: palette.light.userBubble,
                onChanged: c.setUserBubble,
                label: _t('My bubble (optional)', 'My bubble (optional)'),
                hint: '#ECE8E2',
                onPick: () => unawaited(_pick(context, _now('userBubble'), c.setUserBubble)),
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: StudioHexField(
                key: const ValueKey('theme-studio-light-bg-hex'),
                value: palette.light.backdropTop,
                onChanged: (argb) => c.setBackdropColor(argb, dark: false),
                label: _t('Light background (optional)', 'Light page (optional)'),
                hint: '#F7F4EC',
                onPick: () =>
                    unawaited(_pick(context, _now('backdropTop'), (argb) => c.setBackdropColor(argb, dark: false))),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StudioHexField(
                key: const ValueKey('theme-studio-dark-bg-hex'),
                value: palette.dark.backdropTop,
                onChanged: (argb) => c.setBackdropColor(argb, dark: true),
                label: _t('Dark background (optional)', 'Dark page (optional)'),
                hint: '#181614',
                onPick: () => unawaited(
                  _pick(context, _now('backdropTop', dark: true), (argb) => c.setBackdropColor(argb, dark: true)),
                ),
              ),
            ),
          ],
        ),
        StudioChoice<double>(
          label: _t('Background glow', 'Backdrop glow'),
          items: [(0.0, _t('None', 'None')), (0.45, _t('Soft', 'Soft')), (1.0, _t('Strong', 'Full'))],
          value: palette.glowOpacity,
          onChanged: (v) => c.palette((p) => p.copyWith(glowOpacity: v)),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('theme-studio-all-colors'),
              icon: const Icon(AppIcons.color, size: 16),
              label: Text(
                changed == 0 ? _t('All colors', 'All colors') : _t('All colors · $changed items changed', 'All colors · $changed changed'),
              ),
              onPressed: () => unawaited(
                showAppSheet<void>(
                  context,
                  heightFactor: 0.92,
                  builder: (_) => ThemeStudioColorsSheet(controller: c, startDark: previewDark),
                ),
              ),
            ),
            if (changed > 0)
              OutlinedButton.icon(
                key: const ValueKey('theme-studio-harmonize'),
                icon: const Icon(AppIcons.featured, size: 16),
                label: Text(_t('Automatically harmonize with primary color', 'Harmonize from accent')),
                onPressed: c.harmonizeFromSeed,
              ),
          ],
        ),
      ],
      more: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: StudioHexField(
                value: palette.seedDark,
                onChanged: (argb) => c.palette((p) => p.copyWith(seedDark: () => argb)),
                label: _t('Dark primary color (optional)', 'Dark accent'),
                onPick: () => unawaited(
                  _pick(
                    context,
                    _now('primary', dark: true),
                    (argb) => c.palette((p) => p.copyWith(seedDark: () => argb)),
                    opacity: false,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StudioHexField(
                key: const ValueKey('theme-studio-dark-bubble-hex'),
                value: palette.dark.userBubble,
                onChanged: (argb) => c.setUserBubble(argb, dark: true),
                label: _t('Dark bubble (optional)', 'Dark bubble'),
                hint: '#2F2A25',
                onPick: () => unawaited(
                  _pick(context, _now('userBubble', dark: true), (argb) => c.setUserBubble(argb, dark: true)),
                ),
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: StudioHexField(
                key: const ValueKey('theme-studio-light-bg-bottom-hex'),
                value: palette.light.backdropBottom,
                onChanged: (argb) => c.setBackdropBottom(argb, dark: false),
                label: _t('Light gradient bottom (optional)', 'Light bottom end'),
                hint: '#F3EEE2',
                onPick: () =>
                    unawaited(_pick(context, _now('backdropBottom'), (argb) => c.setBackdropBottom(argb, dark: false))),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StudioHexField(
                key: const ValueKey('theme-studio-dark-bg-bottom-hex'),
                value: palette.dark.backdropBottom,
                onChanged: (argb) => c.setBackdropBottom(argb, dark: true),
                label: _t('Dark gradient bottom (optional)', 'Dark bottom end'),
                hint: '#141210',
                onPick: () => unawaited(
                  _pick(context, _now('backdropBottom', dark: true), (argb) => c.setBackdropBottom(argb, dark: true)),
                ),
              ),
            ),
          ],
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 30,
              child: Row(
                children: [
                  Expanded(
                    child: Text(_t('Hue bias for background and text', 'Tint of backgrounds and text'), style: theme.textTheme.bodyMedium),
                  ),
                  Text(
                    hue == null ? _t('Follow primary color', 'Follows the accent') : '${hue.round()}°',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  if (hue != null)
                    TextButton(
                      onPressed: () => c.palette((p) => p.copyWith(tintHue: () => null)),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(_t('Follow primary color', 'Follow the accent')),
                    ),
                ],
              ),
            ),
            HueSlider(
              hue: hue ?? Oklch.fromColor(Color(palette.seed)).h,
              brightness: theme.brightness,
              onChanged: (h) => c.palette((p) => p.copyWith(tintHue: () => h.roundToDouble())),
            ),
          ],
        ),
        StudioSlider(
          label: _t('Color shade', 'Tint strength'),
          value: palette.tintChroma,
          min: 0,
          max: 2,
          fallback: 1,
          format: StudioSlider.times,
          onChanged: (v) => c.palette((p) => p.copyWith(tintChroma: v)),
        ),
        StudioSlider(
          label: _t('Glow intensity', 'Glow strength'),
          value: palette.glowOpacity,
          min: 0,
          max: 1,
          fallback: 1,
          format: StudioSlider.percent,
          onChanged: (v) => c.palette((p) => p.copyWith(glowOpacity: v)),
        ),
      ],
    );
  }
}

class StudioSurfaceGroup extends _Group {
  const StudioSurfaceGroup({
    super.key,
    required super.c,
    required super.open,
    required super.onToggle,
    required this.resolved,
  });

  /// The draft as a theme: where an untouched tuning value is read from.
  final ThemeData resolved;

  @override
  Widget build(BuildContext context) {
    final s = c.pack.surfaces;
    final hasImage = s.backdropImage != null;
    final glass = resolved.extension<DshSurfaces>()!;
    Widget tune(
      String label,
      double? value,
      double max,
      double effective,
      ThemeSurfaceSpec Function(double? v) write, {
      double step = 0.05,
      String Function(double)? format,
    }) => StudioSlider(
      label: label,
      value: value,
      min: 0,
      max: max,
      effective: effective,
      follows: _t('Follow material', 'Follows material'),
      step: step,
      format: format,
      onChanged: (v) => c.surfaces((_) => write(v)),
    );
    return StudioGroup(
      id: 'surfaces',
      title: _t('Materials and background', 'Material & backdrop'),
      open: open,
      onToggle: onToggle,
      basics: [
        StudioChoice<ThemeSurfacePreset>(
          label: _t('Material', 'Material'),
          items: [
            (ThemeSurfacePreset.glass, _t('Frosted glass', 'Frosted glass')),
            (ThemeSurfacePreset.paper, _t('Solid paper', 'Solid paper')),
            (ThemeSurfacePreset.elevated, _t('Embossed card', 'Elevated')),
            (ThemeSurfacePreset.flat, _t('Flat', 'Flat')),
            (ThemeSurfacePreset.outlined, _t('Outline', 'Outlined')),
          ],
          value: s.preset,
          onChanged: c.setPreset,
        ),
        StudioChoice<ThemeBackdropGradient>(
          label: _t('Background gradient direction', 'Backdrop gradient'),
          items: [
            (ThemeBackdropGradient.vertical, _t('Vertical', 'Vertical')),
            (ThemeBackdropGradient.diagonal, _t('Diagonal', 'Diagonal')),
            (ThemeBackdropGradient.horizontal, _t('Horizontal', 'Horizontal')),
            (ThemeBackdropGradient.radial, _t('Radial', 'Radial')),
          ],
          value: s.backdropGradient,
          onChanged: (v) => c.surfaces((s) => s.copyWith(backdropGradient: v)),
        ),
        StudioAssetRow(
          title: _t('Background image', 'Backdrop'),
          pickLabel: _t('Choose background image (PNG / WebP / GIF)', 'Pick a backdrop (PNG / WebP / GIF)'),
          fileName: s.backdropImage,
          missing: c.isMissing(s.backdropImage),
          onPick: () => unawaited(c.pickImage(ThemeImageSlot.backdrop)),
          onClear: () => c.setImage(ThemeImageSlot.backdrop, null),
        ),
        if (hasImage) ...[
          StudioSlider(
            label: _t('Background image opacity', 'Backdrop opacity'),
            value: s.backdropOpacity,
            min: 0,
            max: 1,
            fallback: 0.18,
            step: 0.01,
            format: StudioSlider.percent,
            onChanged: (v) => c.surfaces((s) => s.copyWith(backdropOpacity: v)),
          ),
          StudioSwitch(
            label: _t('Tiled small image', 'Tile the image'),
            value: s.backdropRepeat,
            onChanged: (v) => c.surfaces((s) => s.copyWith(backdropRepeat: v)),
          ),
        ],
      ],
      more: [
        if (hasImage) ...[
          StudioSlider(
            label: _t('Background image blur', 'Backdrop blur'),
            value: s.backdropBlur,
            min: 0,
            max: 40,
            fallback: 0,
            step: 1,
            onChanged: (v) => c.surfaces((s) => s.copyWith(backdropBlur: v)),
          ),
          StudioChoice<ThemeBackdropAlign>(
            label: _t('Background image alignment', 'Backdrop alignment'),
            items: [
              (ThemeBackdropAlign.center, _t('Center', 'Center')),
              (ThemeBackdropAlign.top, _t('Top', 'Top')),
              (ThemeBackdropAlign.bottom, _t('Bottom', 'Bottom')),
            ],
            value: s.backdropAlign,
            onChanged: (v) => c.surfaces((s) => s.copyWith(backdropAlign: v)),
          ),
          StudioSwitch(
            label: _t('Keep animated images playing', 'Keep animated images playing'),
            value: s.backdropAnimate,
            onChanged: (v) => c.surfaces((s) => s.copyWith(backdropAnimate: v)),
          ),
        ],
        StudioChoice<ThemeBackdropPattern>(
          label: _t('Background texture', 'Backdrop pattern'),
          items: [
            (ThemeBackdropPattern.none, _t('None', 'None')),
            (ThemeBackdropPattern.dots, _t('Dots', 'Dots')),
            (ThemeBackdropPattern.grid, _t('Grid', 'Grid')),
            (ThemeBackdropPattern.lines, _t('Horizontal lines', 'Lines')),
            (ThemeBackdropPattern.diagonal, _t('Diagonal lines', 'Diagonal')),
            (ThemeBackdropPattern.cross, _t('Cross star', 'Cross')),
            (ThemeBackdropPattern.waves, _t('Waves', 'Waves')),
            (ThemeBackdropPattern.grain, _t('Grain', 'Grain')),
          ],
          value: s.pattern,
          onChanged: (v) => c.surfaces((s) => s.copyWith(pattern: v)),
        ),
        if (s.pattern != ThemeBackdropPattern.none) ...[
          StudioSlider(
            label: _t('Texture depth', 'Pattern strength'),
            value: s.patternOpacity,
            min: 0,
            max: 1,
            fallback: 0.06,
            step: 0.01,
            format: StudioSlider.percent,
            onChanged: (v) => c.surfaces((s) => s.copyWith(patternOpacity: v)),
          ),
          StudioSlider(
            label: _t('Texture density', 'Pattern spacing'),
            value: s.patternScale,
            min: 0.5,
            max: 3,
            fallback: 1,
            step: 0.1,
            format: StudioSlider.times,
            onChanged: (v) => c.surfaces((s) => s.copyWith(patternScale: v)),
          ),
        ],
        StudioChoice<ThemeGlowLayout>(
          label: _t('Glow position', 'Glow position'),
          items: [
            (ThemeGlowLayout.corners, _t('Two corners', 'Corners')),
            (ThemeGlowLayout.top, _t('Top', 'Top')),
            (ThemeGlowLayout.bottom, _t('Bottom', 'Bottom')),
            (ThemeGlowLayout.center, _t('Middle', 'Center')),
          ],
          value: s.glowLayout,
          onChanged: (v) => c.surfaces((s) => s.copyWith(glowLayout: v)),
        ),
        StudioCaption(_t('Material fine-tuning (untouched ones follow the material)', 'Material tuning (untouched values follow the material)')),
        tune(
          _t('Top bar blur', 'Top bar blur'),
          s.chromeBlur,
          40,
          glass.chrome.blurSigma,
          (v) => s.copyWith(chromeBlur: () => v),
          step: 1,
        ),
        tune(
          _t('Panel blur', 'Sheet blur'),
          s.sheetBlur,
          40,
          glass.sheet.blurSigma,
          (v) => s.copyWith(sheetBlur: () => v),
          step: 1,
        ),
        tune(
          _t('Card opacity', 'Card opacity'),
          s.cardOpacity,
          1,
          glass.card.fill.a,
          (v) => s.copyWith(cardOpacity: () => v),
          format: StudioSlider.percent,
        ),
        tune(
          _t('Capsule opacity', 'Pill opacity'),
          s.pillOpacity,
          1,
          glass.pill.fill.a,
          (v) => s.copyWith(pillOpacity: () => v),
          format: StudioSlider.percent,
        ),
        tune(
          _t('Stroke width', 'Edge width'),
          s.hairlineWidth,
          3,
          glass.chrome.hairlineWidth,
          (v) => s.copyWith(hairlineWidth: () => v),
          step: 0.1,
        ),
        // The last two scale what the material has: untouched is all of it.
        tune(
          _t('Edge highlight', 'Edge highlight'),
          s.rimOpacity,
          1,
          1,
          (v) => s.copyWith(rimOpacity: () => v),
          format: StudioSlider.percent,
        ),
        tune(
          _t('Shadow', 'Shadow'),
          s.shadowOpacity,
          1,
          1,
          (v) => s.copyWith(shadowOpacity: () => v),
          format: StudioSlider.percent,
        ),
      ],
    );
  }
}

/// One font role: a built-in face, a font file already in the pack, or a new file.
class _FontChoice extends StatelessWidget {
  const _FontChoice({required this.c, required this.role, required this.label});

  final ThemeStudioController c;
  final ThemeFontRole role;
  final String label;

  @override
  Widget build(BuildContext context) {
    final code = role == ThemeFontRole.code;
    final current = c.fontOf(role);
    // 'mono', 'monospace' and 'JetBrainsMono' are all accepted everywhere; each role offers the ones it tells apart.
    final shown = code
        ? (current == 'mono' ? 'monospace' : current)
        : (current == 'monospace' || current == 'JetBrainsMono' ? 'mono' : current);
    final builtIn = code
        ? [('JetBrainsMono', 'JetBrains Mono'), ('monospace', _t('System monospace', 'System mono'))]
        : [('system', _t('System', 'System')), ('serif', _t('Serif', 'Serif')), ('mono', _t('Monospace', 'Mono'))];
    final files = {...c.fontFiles, if (ThemeTypographySpec.isCustomFontAsset(current)) current};
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StudioCaption(label),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final (value, name) in builtIn)
              CapsuleChoiceChip(label: name, selected: shown == value, onSelected: () => c.chooseFont(role, value)),
            for (final file in files)
              CapsuleChoiceChip(
                label: file,
                icon: AppIcons.files,
                selected: current == file,
                onSelected: () => c.chooseFont(role, file),
              ),
            ActionChip(
              key: ValueKey('theme-studio-font-${role.name}'),
              avatar: const Icon(AppIcons.add, size: 14),
              label: Text(_t('Choose font file', 'Pick a font file')),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: const StadiumBorder(),
              onPressed: () => unawaited(c.pickFont(role)),
            ),
          ],
        ),
        if (ThemeTypographySpec.isCustomFontAsset(current) && c.isMissing(current)) StudioMissingNote(current),
      ],
    );
  }
}

class StudioTypographyGroup extends _Group {
  const StudioTypographyGroup({super.key, required super.c, required super.open, required super.onToggle});

  @override
  Widget build(BuildContext context) {
    final t = c.pack.typography;
    return StudioGroup(
      id: 'typography',
      title: _t('Font', 'Fonts'),
      open: open,
      onToggle: onToggle,
      basics: [
        _FontChoice(
          c: c,
          role: ThemeFontRole.reading,
          label: _t('Reply font (.ttf /.otf also work)', 'Reply font (.ttf / .otf work too)'),
        ),
        StudioChoice<double>(
          label: _t('Reply line spacing', 'Reply line spacing'),
          items: [(1.45, _t('Compact', 'Compact')), (1.55, _t('Standard', 'Standard')), (1.68, _t('Relaxed', 'Open'))],
          value: t.readingLineHeight,
          onChanged: (v) => c.typography((t) => t.copyWith(readingLineHeight: v)),
        ),
      ],
      more: [
        _FontChoice(c: c, role: ThemeFontRole.ui, label: _t('UI font', 'Interface font')),
        _FontChoice(c: c, role: ThemeFontRole.heading, label: _t('Title font', 'Heading font')),
        _FontChoice(c: c, role: ThemeFontRole.code, label: _t('Code font', 'Code font')),
        StudioSwitch(
          label: _t('Use the reply font for reply body text', 'Use the reply font for replies'),
          value: c.pack.components.useReadingFontForReply,
          onChanged: (v) => c.components((p) => p.copyWith(useReadingFontForReply: v)),
        ),
        StudioSlider(
          label: _t('Reply font size', 'Reply size'),
          value: t.readingScale,
          min: 0.85,
          max: 1.25,
          fallback: 1,
          step: 0.01,
          format: StudioSlider.times,
          onChanged: (v) => c.typography((t) => t.copyWith(readingScale: v)),
        ),
        StudioSlider(
          label: _t('Reply line spacing (exact)', 'Reply line spacing (exact)'),
          value: t.readingLineHeight,
          min: 1.2,
          max: 2,
          fallback: 1.55,
          step: 0.01,
          onChanged: (v) => c.typography((t) => t.copyWith(readingLineHeight: v)),
        ),
        StudioSlider(
          label: _t('Reply letter spacing', 'Reply letter spacing'),
          value: t.readingLetterSpacing,
          min: -0.5,
          max: 2,
          fallback: 0,
          step: 0.1,
          onChanged: (v) => c.typography((t) => t.copyWith(readingLetterSpacing: v)),
        ),
        StudioSlider(
          label: _t('Title font size', 'Heading size'),
          value: t.headingScale,
          min: 0.85,
          max: 1.35,
          fallback: 1,
          step: 0.01,
          format: StudioSlider.times,
          onChanged: (v) => c.typography((t) => t.copyWith(headingScale: v)),
        ),
        StudioSlider(
          label: _t('Title letter spacing', 'Heading letter spacing'),
          value: t.headingLetterSpacing,
          min: -1,
          max: 4,
          fallback: 0,
          step: 0.1,
          onChanged: (v) => c.typography((t) => t.copyWith(headingLetterSpacing: v)),
        ),
        StudioChoice<int?>(
          label: _t('Title weight', 'Heading weight'),
          items: [
            (null, _t('Default', 'Default')),
            for (final weight in const [300, 400, 500, 600, 700, 800, 900]) (weight, '$weight'),
          ],
          value: t.headingWeight,
          onChanged: (v) => c.typography((t) => t.copyWith(headingWeight: () => v)),
        ),
        StudioSlider(
          label: _t('Code font size', 'Code size'),
          value: t.codeScale,
          min: 0.85,
          max: 1.2,
          fallback: 1,
          step: 0.01,
          format: StudioSlider.times,
          onChanged: (v) => c.typography((t) => t.copyWith(codeScale: v)),
        ),
      ],
    );
  }
}

class StudioShapeGroup extends _Group {
  const StudioShapeGroup({
    super.key,
    required super.c,
    required super.open,
    required super.onToggle,
    required this.resolved,
  });

  /// The draft as a theme: where a radius that follows the overall roundness is read from.
  final ThemeData resolved;

  @override
  Widget build(BuildContext context) {
    final s = c.pack.shapes;
    final style = resolved.extension<DshThemeStyle>()!;
    Widget radius(String label, double? value, double effective, ThemeShapeSpec Function(double? v) write) =>
        StudioSlider(
          label: label,
          value: value,
          min: 0,
          max: 36,
          step: 1,
          effective: effective,
          follows: _t('Follow overall', 'Follows overall'),
          onChanged: (v) => c.shapes((_) => write(v)),
        );
    return StudioGroup(
      id: 'shapes',
      title: _t('Shape and spacing', 'Shape & spacing'),
      open: open,
      onToggle: onToggle,
      basics: [
        StudioChoice<double>(
          label: _t('Rounded', 'Corners'),
          items: [
            (0.28, _t('Sharp', 'Sharp')),
            (0.85, _t('Slightly rounded', 'Gentle')),
            (1.0, _t('Standard', 'Standard')),
            (1.32, _t('Round', 'Soft')),
          ],
          value: s.cornerScale,
          onChanged: (v) => c.shapes((s) => s.copyWith(cornerScale: v)),
        ),
        StudioChoice<double>(
          label: _t('Spacing', 'Density'),
          items: [(16.0, _t('Compact', 'Compact')), (24.0, _t('Standard', 'Standard')), (30.0, _t('Loose', 'Airy'))],
          value: s.turnGap,
          // One choice sets all three gaps; each has its own slider under "More options".
          onChanged: (v) => c.shapes(
            (s) => s.copyWith(
              turnGap: v,
              inTurnGap: v <= 18 ? 6.0 : (v >= 28 ? 10.0 : 8.0),
              gutter: v <= 18 ? 14.0 : 16.0,
            ),
          ),
        ),
      ],
      more: [
        StudioChoice<ThemeCornerStyle>(
          label: _t('Corner style', 'Corner style'),
          items: [
            (ThemeCornerStyle.squircle, _t('Round', 'Smooth')),
            (ThemeCornerStyle.round, _t('Rounded corners', 'Round')),
            (ThemeCornerStyle.bevel, _t('Cut corner', 'Bevel')),
          ],
          value: s.cornerStyle,
          onChanged: (v) => c.shapes((s) => s.copyWith(cornerStyle: v)),
        ),
        StudioChoice<ThemeBubbleCorners>(
          label: _t('Bubble corners', 'Bubble corners'),
          items: [
            (ThemeBubbleCorners.uniform, _t('Same corners', 'Even')),
            (ThemeBubbleCorners.tail, _t('With small tail', 'Tail')),
            (ThemeBubbleCorners.leaf, _t('Leaf', 'Leaf')),
          ],
          value: s.bubbleCorners,
          onChanged: (v) => c.shapes((s) => s.copyWith(bubbleCorners: v)),
        ),
        StudioSlider(
          label: _t('Overall corner radius', 'Overall roundness'),
          value: s.cornerScale,
          min: 0,
          max: 1.6,
          fallback: 1,
          step: 0.01,
          format: StudioSlider.times,
          onChanged: (v) => c.shapes((s) => s.copyWith(cornerScale: v)),
        ),
        radius(
          _t('Bubble corner radius', 'Bubble radius'),
          s.bubbleRadius,
          style.bubbleRadius,
          (v) => s.copyWith(bubbleRadius: () => v),
        ),
        radius(_t('Card corner radius', 'Card radius'), s.cardRadius, style.cardRadius, (v) => s.copyWith(cardRadius: () => v)),
        radius(
          _t('Code block corner radius', 'Code block radius'),
          s.codeRadius,
          style.codeRadius,
          (v) => s.copyWith(codeRadius: () => v),
        ),
        radius(
          _t('Input corner radius', 'Composer radius'),
          s.composerRadius,
          style.composerRadius,
          (v) => s.copyWith(composerRadius: () => v),
        ),
        StudioSlider(
          label: _t('Bubble horizontal padding', 'Bubble side padding'),
          value: s.bubblePadH,
          min: 10,
          max: 24,
          fallback: 16,
          step: 1,
          onChanged: (v) => c.shapes((s) => s.copyWith(bubblePadH: v)),
        ),
        StudioSlider(
          label: _t('Bubble vertical padding', 'Bubble top and bottom padding'),
          value: s.bubblePadV,
          min: 6,
          max: 16,
          fallback: 8,
          step: 1,
          onChanged: (v) => c.shapes((s) => s.copyWith(bubblePadV: v)),
        ),
        StudioSlider(
          label: _t('Bubble max width', 'Bubble max width'),
          value: s.bubbleMaxWidth,
          min: 0.65,
          max: 0.92,
          fallback: 0.82,
          step: 0.01,
          format: StudioSlider.percent,
          onChanged: (v) => c.shapes((s) => s.copyWith(bubbleMaxWidth: v)),
        ),
        StudioSlider(
          label: _t('Stroke width', 'Border width'),
          value: s.borderWidth,
          min: 0,
          max: 2.5,
          fallback: 0.5,
          step: 0.1,
          onChanged: (v) => c.shapes((s) => s.copyWith(borderWidth: v)),
        ),
        StudioSlider(
          label: _t('Between conversation turns', 'Between turns'),
          value: s.turnGap,
          min: 12,
          max: 40,
          fallback: 24,
          step: 1,
          onChanged: (v) => c.shapes((s) => s.copyWith(turnGap: v)),
        ),
        StudioSlider(
          label: _t('Between messages in the same turn', 'Within a turn'),
          value: s.inTurnGap,
          min: 4,
          max: 20,
          fallback: 8,
          step: 1,
          onChanged: (v) => c.shapes((s) => s.copyWith(inTurnGap: v)),
        ),
        StudioSlider(
          label: _t('Left/right margins', 'Side margin'),
          value: s.gutter,
          min: 10,
          max: 28,
          fallback: 16,
          step: 1,
          onChanged: (v) => c.shapes((s) => s.copyWith(gutter: v)),
        ),
      ],
    );
  }
}

class StudioComponentGroup extends _Group {
  const StudioComponentGroup({super.key, required super.c, required super.open, required super.onToggle});

  @override
  Widget build(BuildContext context) {
    final p = c.pack.components;
    return StudioGroup(
      id: 'components',
      title: _t('UI components', 'Components'),
      open: open,
      onToggle: onToggle,
      basics: [
        StudioChoice<ThemeHeaderStyle>(
          label: _t('Top bar', 'Top bar'),
          items: [
            (ThemeHeaderStyle.glass, _t('Glass', 'Glass')),
            (ThemeHeaderStyle.ghost, _t('Transparent borderless', 'Ghost')),
            (ThemeHeaderStyle.outlined, _t('Thin border', 'Outlined')),
            (ThemeHeaderStyle.minimal, _t('Soft solid', 'Minimal')),
          ],
          value: p.headerStyle,
          onChanged: (v) => c.components((p) => p.copyWith(headerStyle: v)),
        ),
        StudioChoice<ThemeComposerStyle>(
          label: _t('Input box', 'Composer'),
          items: [
            (ThemeComposerStyle.floatingGlass, _t('Glass', 'Glass')),
            (ThemeComposerStyle.solidPaper, _t('Solid paper', 'Solid paper')),
            (ThemeComposerStyle.outlined, _t('Outline', 'Outlined')),
          ],
          value: p.composerStyle,
          onChanged: (v) => c.components((p) => p.copyWith(composerStyle: v)),
        ),
        StudioChoice<ThemeSendButtonStyle>(
          label: _t('Send button', 'Send button'),
          items: [
            (ThemeSendButtonStyle.primary, _t('Primary', 'Accent')),
            (ThemeSendButtonStyle.ink, _t('Dark ink reverse', 'Ink')),
            (ThemeSendButtonStyle.tonal, _t('Soft light background', 'Tonal')),
            (ThemeSendButtonStyle.outlined, _t('Outline', 'Outlined')),
          ],
          value: p.sendButtonStyle,
          onChanged: (v) => c.components((p) => p.copyWith(sendButtonStyle: v)),
        ),
        StudioChoice<ThemeUserBubbleStyle>(
          label: _t('My messages', 'My messages'),
          items: [
            (ThemeUserBubbleStyle.soft, _t('Soft bubble', 'Soft')),
            (ThemeUserBubbleStyle.outlined, _t('Thin border', 'Outlined')),
            (ThemeUserBubbleStyle.accent, _t('Primary light background', 'Accent')),
            (ThemeUserBubbleStyle.gradient, _t('Flowing light gradient', 'Gradient')),
            (ThemeUserBubbleStyle.minimal, _t('Right vertical line', 'Side rule')),
          ],
          value: p.userBubbleStyle,
          onChanged: (v) => c.components((p) => p.copyWith(userBubbleStyle: v)),
        ),
        StudioChoice<ThemeAssistantStyle>(
          label: _t('Assistant reply', 'Replies'),
          items: [
            (ThemeAssistantStyle.plain, _t('Plain layout', 'Plain')),
            (ThemeAssistantStyle.card, _t('Card', 'Card')),
            (ThemeAssistantStyle.glass, _t('Frosted glass card', 'Glass card')),
            (ThemeAssistantStyle.leftRule, _t('Left guide line', 'Side rule')),
            (ThemeAssistantStyle.quote, _t('Quote block', 'Quote')),
          ],
          value: p.assistantStyle,
          onChanged: (v) => c.components((p) => p.copyWith(assistantStyle: v)),
        ),
        StudioChoice<ThemeCodeBlockStyle>(
          label: _t('Code block', 'Code blocks'),
          items: [
            (ThemeCodeBlockStyle.well, _t('Dark base', 'Well')),
            (ThemeCodeBlockStyle.outlined, _t('Outline', 'Outlined')),
            (ThemeCodeBlockStyle.card, _t('Card', 'Card')),
          ],
          value: p.codeBlockStyle,
          onChanged: (v) => c.components((p) => p.copyWith(codeBlockStyle: v)),
        ),
      ],
      more: [
        StudioChoice<ThemeSendButtonShape>(
          label: _t('Send button shape', 'Send button shape'),
          items: [
            (ThemeSendButtonShape.circle, _t('Circle', 'Circle')),
            (ThemeSendButtonShape.squircle, _t('Rounded square', 'Rounded')),
            (ThemeSendButtonShape.square, _t('Square', 'Square')),
          ],
          value: p.sendButtonShape,
          onChanged: (v) => c.components((p) => p.copyWith(sendButtonShape: v)),
        ),
        StudioChoice<ThemeCodeHeaderStyle>(
          label: _t('Code block header bar', 'Code block header'),
          items: [
            (ThemeCodeHeaderStyle.bar, _t('Fill', 'Filled')),
            (ThemeCodeHeaderStyle.plain, _t('Text only', 'Text only')),
          ],
          value: p.codeHeaderStyle,
          onChanged: (v) => c.components((p) => p.copyWith(codeHeaderStyle: v)),
        ),
        StudioChoice<ThemeTurnDivider>(
          label: _t('Separation between conversation turns', 'Divider between turns'),
          items: [
            (ThemeTurnDivider.none, _t('None', 'None')),
            (ThemeTurnDivider.hairline, _t('Thin line', 'Hairline')),
            (ThemeTurnDivider.dashed, _t('Dashed', 'Dashed')),
            (ThemeTurnDivider.dots, _t('Dots', 'Dots')),
            (ThemeTurnDivider.fade, _t('Soft fade out', 'Fade')),
          ],
          value: p.turnDivider,
          onChanged: (v) => c.components((p) => p.copyWith(turnDivider: v)),
        ),
        StudioChoice<ThemeHeadingStyle>(
          label: _t('Headings in replies', 'Headings in replies'),
          items: [
            (ThemeHeadingStyle.plain, _t('Normal', 'Plain')),
            (ThemeHeadingStyle.accent, _t('Colored', 'Coloured')),
            (ThemeHeadingStyle.underline, _t('Underline', 'Underlined')),
            (ThemeHeadingStyle.marker, _t('Small vertical bar', 'Marker')),
          ],
          value: p.headingStyle,
          onChanged: (v) => c.components((p) => p.copyWith(headingStyle: v)),
        ),
        StudioChoice<ThemeBulletStyle>(
          label: _t('List marker', 'List bullets'),
          items: [
            (ThemeBulletStyle.dot, _t('Bullet •', 'Dot •')),
            (ThemeBulletStyle.dash, _t('Dash –', 'Dash –')),
            (ThemeBulletStyle.diamond, _t('Diamond ◆', 'Diamond ◆')),
            (ThemeBulletStyle.arrow, _t('Arrow ›', 'Arrow ›')),
            (ThemeBulletStyle.square, _t('Square ▪', 'Square ▪')),
          ],
          value: p.bulletStyle,
          onChanged: (v) => c.components((p) => p.copyWith(bulletStyle: v)),
        ),
        StudioChoice<ThemeHeaderTitleFont>(
          label: _t('Which font to use for the top bar title', 'Top bar title font'),
          items: [
            (ThemeHeaderTitleFont.ui, _t('UI font', 'Interface')),
            (ThemeHeaderTitleFont.heading, _t('Title font', 'Heading')),
            (ThemeHeaderTitleFont.code, _t('Code font', 'Code')),
          ],
          value: p.headerTitleFont,
          onChanged: (v) => c.components((p) => p.copyWith(headerTitleFont: v)),
        ),
        StudioLocalizedText(
          label: _t('My label', 'My label'),
          value: p.userLabel,
          maxLength: 16,
          onChanged: (v) => c.components((p) => p.copyWith(userLabel: () => v)),
        ),
        StudioLocalizedText(
          label: _t('Assistant label', 'Assistant label'),
          value: p.assistantLabel,
          maxLength: 16,
          onChanged: (v) => c.components((p) => p.copyWith(assistantLabel: () => v)),
        ),
        StudioLocalizedText(
          label: _t('Input box placeholder', 'Composer hint'),
          value: p.composerHint,
          maxLength: 30,
          onChanged: (v) => c.components((p) => p.copyWith(composerHint: () => v)),
        ),
        StudioAssetRow(
          title: _t('Assistant avatar', 'Assistant avatar'),
          pickLabel: _t('Choose assistant avatar', 'Pick an assistant avatar'),
          fileName: p.assistantAvatar,
          missing: c.isMissing(p.assistantAvatar),
          onPick: () => unawaited(c.pickImage(ThemeImageSlot.assistantAvatar)),
          onClear: () => c.setImage(ThemeImageSlot.assistantAvatar, null),
        ),
        StudioAssetRow(
          title: _t('My avatar', 'My avatar'),
          pickLabel: _t('Choose my avatar', 'Pick my avatar'),
          fileName: p.userAvatar,
          missing: c.isMissing(p.userAvatar),
          onPick: () => unawaited(c.pickImage(ThemeImageSlot.userAvatar)),
          onClear: () => c.setImage(ThemeImageSlot.userAvatar, null),
        ),
      ],
    );
  }
}

class StudioEmptyStateGroup extends _Group {
  const StudioEmptyStateGroup({super.key, required super.c, required super.open, required super.onToggle});

  @override
  Widget build(BuildContext context) {
    final e = c.pack.emptyState;
    final drawsGlyph = e.heroStyle == ThemeHeroStyle.glyph || e.heroStyle == ThemeHeroStyle.seal;
    return StudioGroup(
      id: 'empty',
      title: _t('New chat page', 'New chat page'),
      open: open,
      onToggle: onToggle,
      basics: [
        StudioChoice<ThemeEmptyLayout>(
          label: _t('Layout', 'Layout'),
          items: [
            (ThemeEmptyLayout.centered, _t('Center', 'Centered')),
            (ThemeEmptyLayout.editorial, _t('Left', 'Left aligned')),
            (ThemeEmptyLayout.compact, _t('Compact', 'Compact')),
          ],
          value: e.layout,
          onChanged: (v) => c.emptyState((e) => e.copyWith(layout: v)),
        ),
        StudioChoice<ThemeHeroStyle>(
          label: _t('Key visual', 'Hero'),
          items: [
            (ThemeHeroStyle.whale, _t('Whale tail', 'Whale')),
            (ThemeHeroStyle.badge, _t('Badge', 'Badge')),
            (ThemeHeroStyle.glyph, _t('Text', 'Glyph')),
            (ThemeHeroStyle.seal, _t('Stamp', 'Seal')),
            (ThemeHeroStyle.customImage, _t('Custom image', 'Own image')),
            (ThemeHeroStyle.hidden, _t('Do not show', 'Hidden')),
          ],
          value: e.heroStyle,
          // Without an image yet, the choice only takes once one is picked.
          onChanged: (v) => v == ThemeHeroStyle.customImage && e.heroImage == null
              ? unawaited(c.pickImage(ThemeImageSlot.hero))
              : c.emptyState((e) => e.copyWith(heroStyle: v)),
        ),
        if (drawsGlyph)
          StudioField.text(
            key: const ValueKey('theme-studio-hero-glyph'),
            value: e.heroGlyph ?? '',
            onChanged: (text) => c.emptyState((e) => e.copyWith(heroGlyph: () => _blankToNull(text))),
            label: _t('Text on the hero visual (1–4 characters)', 'Hero characters (1–4)'),
            maxLength: 4,
            errorText: e.heroGlyph == null ? _t('Fill here', 'Required') : null,
          ),
        if (e.heroStyle == ThemeHeroStyle.customImage)
          StudioAssetRow(
            title: _t('Hero image', 'Hero image'),
            pickLabel: _t('Select the key visual (PNG / WebP / GIF)', 'Pick a hero image (PNG / WebP / GIF)'),
            fileName: e.heroImage,
            missing: c.isMissing(e.heroImage),
            onPick: () => unawaited(c.pickImage(ThemeImageSlot.hero)),
            onClear: () => c.setImage(ThemeImageSlot.hero, null),
          ),
        StudioChoice<ThemeSuggestionsDisplay>(
          label: _t('Suggestion card', 'Suggestions'),
          items: [
            (ThemeSuggestionsDisplay.expanded, _t('Expand', 'Expanded')),
            (ThemeSuggestionsDisplay.grid, _t('Two columns', 'Two columns')),
            (ThemeSuggestionsDisplay.collapsible, _t('Collapse', 'Collapsed')),
          ],
          value: e.suggestionsDisplay,
          // The collapsed list is a quieter page: no connection subtitle, paper cards.
          onChanged: (v) => c.update(
            c.pack.copyWith(
              emptyState: c.pack.emptyState.copyWith(
                suggestionsDisplay: v,
                showConnectedSubtitle: v != ThemeSuggestionsDisplay.collapsible,
              ),
              components: v == ThemeSuggestionsDisplay.collapsible
                  ? c.pack.components.copyWith(suggestionCardStyle: ThemeSuggestionCardStyle.paper)
                  : null,
            ),
          ),
        ),
      ],
      more: [
        StudioSlider(
          label: _t('Hero visual size', 'Hero size'),
          value: e.heroScale,
          min: 0.6,
          max: 2,
          fallback: 1,
          format: StudioSlider.times,
          onChanged: (v) => c.emptyState((e) => e.copyWith(heroScale: v)),
        ),
        StudioLocalizedText(
          label: _t('Greeting', 'Greeting'),
          value: e.greeting,
          maxLength: 40,
          onChanged: (v) => c.emptyState((e) => e.copyWith(greeting: () => v)),
        ),
        StudioLocalizedText(
          label: _t('Subtitle', 'Subtitle'),
          value: e.subtitle,
          maxLength: 60,
          onChanged: (v) => c.emptyState((e) => e.copyWith(subtitle: () => v)),
        ),
        StudioSwitch(
          label: _t('Use reply font for greeting', 'Use the reply font for the greeting'),
          value: e.useReadingFontForGreeting,
          onChanged: (v) => c.emptyState((e) => e.copyWith(useReadingFontForGreeting: v)),
        ),
        StudioSwitch(
          label: _t('Show subtitle after connecting', 'Show the subtitle once connected'),
          value: e.showConnectedSubtitle,
          onChanged: (v) => c.emptyState((e) => e.copyWith(showConnectedSubtitle: v)),
        ),
        StudioChoice<ThemeSuggestionCardStyle>(
          label: _t('Suggestion card style', 'Suggestion card style'),
          items: [
            (ThemeSuggestionCardStyle.glass, _t('Glass', 'Glass')),
            (ThemeSuggestionCardStyle.paper, _t('Paper', 'Paper')),
            (ThemeSuggestionCardStyle.outlined, _t('Outline', 'Outlined')),
            (ThemeSuggestionCardStyle.minimal, _t('Minimal', 'Minimal')),
          ],
          value: c.pack.components.suggestionCardStyle,
          onChanged: (v) => c.components((p) => p.copyWith(suggestionCardStyle: v)),
        ),
      ],
    );
  }
}
