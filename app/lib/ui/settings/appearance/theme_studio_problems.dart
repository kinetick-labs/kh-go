// Turns the pack parser's messages ("shapes.cornerScale must be between 0.0 and 1.6") into the Theme Studio's
// own words: the field by the name its control carries, the rule in a short sentence.

import 'theme_studio_colors.dart' show studioColorName;

/// A field's path in theme.json → the name on its control.
const _fieldNames = <String, String>{
  'id': 'Theme ID',
  'name': 'Theme name',
  'description': 'One-line description',
  'title': 'Name',
  'title.zh': 'Chinese name',
  'title.en': 'English name',
  'tags': 'Tags',
  'tag': 'Tags',
  'author': 'Author',
  'license': 'License',
  'source': 'Source link',
  'palette.seed': 'Primary color',
  'palette.seedDark': 'Primary color in dark mode',
  'palette.tintHue': 'Hue that the background and text lean toward',
  'palette.tintChroma': 'How saturated the hue is',
  'palette.glowOpacity': 'Glow strength',
  'surfaces.preset': 'Material',
  'surfaces.chromeBlur': 'Top bar blur',
  'surfaces.sheetBlur': 'Panel blur',
  'surfaces.cardOpacity': 'Card opacity',
  'surfaces.pillOpacity': 'Pill opacity',
  'surfaces.hairlineWidth': 'Material outline width',
  'surfaces.rimOpacity': 'Edge highlight',
  'surfaces.shadowOpacity': 'Shadow',
  'surfaces.backdropImage': 'Background image',
  'surfaces.backdropOpacity': 'Background image opacity',
  'surfaces.backdropRepeat': 'Tile small images',
  'surfaces.backdropAnimate': 'Keep animated images playing',
  'surfaces.backdropBlur': 'Background image blur',
  'surfaces.backdropAlign': 'Background image alignment',
  'surfaces.pattern': 'Background texture',
  'surfaces.patternOpacity': 'Texture strength',
  'surfaces.patternScale': 'Texture density',
  'surfaces.glowLayout': 'Glow position',
  'surfaces.backdropGradient': 'Background gradient direction',
  'typography.uiFont': 'UI font',
  'typography.readingFont': 'Reply font',
  'typography.headingFont': 'Heading font',
  'typography.codeFont': 'Code font',
  'typography.readingScale': 'Reply font size',
  'typography.readingLineHeight': 'Reply line spacing',
  'typography.readingLetterSpacing': 'Reply letter spacing',
  'typography.headingScale': 'Heading font size',
  'typography.headingLetterSpacing': 'Heading letter spacing',
  'typography.headingWeight': 'Heading weight',
  'typography.codeScale': 'Code font size',
  'shapes.cornerScale': 'Overall corner radius',
  'shapes.cornerStyle': 'Corner style',
  'shapes.bubbleCorners': 'Bubble corners',
  'shapes.bubbleRadius': 'Bubble corner radius',
  'shapes.cardRadius': 'Card corner radius',
  'shapes.codeRadius': 'Code block corner radius',
  'shapes.composerRadius': 'Input field corner radius',
  'shapes.bubblePadH': 'Bubble horizontal padding',
  'shapes.bubblePadV': 'Bubble vertical padding',
  'shapes.bubbleMaxWidth': 'Bubble max width',
  'shapes.borderWidth': 'Outline width',
  'shapes.turnGap': 'Between turns',
  'shapes.inTurnGap': 'Between messages in the same turn',
  'shapes.gutter': 'Page side margins',
  'components.headerStyle': 'Top bar',
  'components.composerStyle': 'Input field',
  'components.sendButtonStyle': 'Send button',
  'components.sendButtonShape': 'Send button shape',
  'components.userBubbleStyle': 'My messages',
  'components.assistantStyle': 'Assistant replies',
  'components.codeBlockStyle': 'Code block',
  'components.codeHeaderStyle': 'Code block title bar',
  'components.turnDivider': 'Divider between turns',
  'components.headingStyle': 'Headings in replies',
  'components.bulletStyle': 'List bullets',
  'components.headerTitleFont': 'Which font the top bar title uses',
  'components.suggestionCardStyle': 'Suggestion card style',
  'components.useReadingFontForReply': 'Reply body uses the reply font',
  'components.userLabel': 'My small label',
  'components.assistantLabel': 'Assistant label',
  'components.composerHint': 'Input field hint',
  'components.assistantAvatar': 'Assistant avatar',
  'components.userAvatar': 'My avatar',
  'emptyState.layout': 'Layout of the new chat page',
  'emptyState.heroStyle': 'Key visual',
  'emptyState.heroImage': 'Hero image',
  'emptyState.heroGlyph': 'Text on the key visual',
  'emptyState.heroScale': 'Key visual size',
  'emptyState.greeting': 'Greeting',
  'emptyState.subtitle': 'Subtitle',
  'emptyState.useReadingFontForGreeting': 'Greeting uses the reply font',
  'emptyState.showConnectedSubtitle': 'Show subtitle once connected',
  'emptyState.suggestionsDisplay': 'Suggestion cards',
};

/// The control's name for [path], or null when no control edits it.
String? _fieldName(String path) {
  final name = _fieldNames[path];
  if (name != null) return name;
  for (final (mode, label) in const [('light', 'Light'), ('dark', 'Dark')]) {
    final prefix = 'palette.$mode.';
    if (!path.startsWith(prefix)) continue;
    final color = studioColorName(path.substring(prefix.length), english: true);
    return color == null ? null : '$label · $color';
  }
  // One half of a text the pack supplies in two languages.
  for (final (suffix, label) in const [('.zh', 'Chinese'), ('.en', 'English')]) {
    if (!path.endsWith(suffix)) continue;
    final base = _fieldNames[path.substring(0, path.length - suffix.length)];
    return base == null ? null : '$base ($label)';
  }
  return null;
}

String _plain(String number) => number.replaceFirst(RegExp(r'\.0$'), '');

/// [message] from the pack parser, said the way the studio's controls are labelled. A message in a form this
/// does not know comes back as it was.
String studioProblemText(String message) {
  final unknown = RegExp(r'^Unknown theme\.json field: (.+)$').firstMatch(message);
  if (unknown != null) {
    return 'There is no field called "${unknown[1]}".';
  }
  final text = message.startsWith('theme.json ') ? message.substring('theme.json '.length) : message;
  final space = text.indexOf(' ');
  if (space <= 0) return message;
  final path = text.substring(0, space);
  final rule = text.substring(space + 1);
  final known = _fieldName(path);
  final name = '’${known ?? path}’';
  final range = RegExp(r'between (\S+) and (\S+)$').firstMatch(rule);
  if (rule.startsWith('must be between ') && range != null) {
    return '$name must be between ${_plain(range[1]!)} and ${_plain(range[2]!)}.';
  }
  if (rule.startsWith('must be a multiple of 100') && range != null) {
    return '$name must be a whole hundred between ${range[1]} and ${range[2]}.';
  }
  if (rule.startsWith('is not supported') || rule.startsWith('is not a supported')) return 'Unknown item $name.';
  if (rule == 'is invalid') return '$name is filled in incorrectly.';
  if (rule.startsWith('must be #RRGGBB')) return 'The color for $name must be written as #RRGGBB.';
  if (rule.contains('or a local ')) return '$name must be a built-in font, or a font file from the package.';
  if (rule.startsWith('must be a local ')) return '$name must be a file from the package.';
  if (rule.startsWith('is required when ')) return '$name is not filled in yet.';
  if (rule == 'must be a boolean') return '$name can only be true or false.';
  if (rule == 'must be an object' || rule == 'must be a string') return '$name is written incorrectly.';
  if (rule == 'needs zh or en') return '$name needs at least Chinese or English.';
  final length = RegExp(r'^must be (?:non-empty up to|1 to) (\d+) char').firstMatch(rule);
  if (length != null) return '$name must be 1 to ${length[1]} characters.';
  return switch (path) {
    'id' => 'Theme ID may only use lowercase letters, digits and hyphens, up to 40 characters.',
    'tags' when rule.contains('unique') => 'Tags cannot repeat.',
    'tags' => 'At most 8 tags.',
    'source' => 'The source link must start with https://.',
    _ => message,
  };
}
