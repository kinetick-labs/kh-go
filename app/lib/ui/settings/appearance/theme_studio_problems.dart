// Turns the pack parser's messages ("shapes.cornerScale must be between 0.0 and 1.6") into the Theme Studio's
// own words: the field by the name its control carries, the rule in a short sentence.

import '../../../l10n/l10n.dart';
import 'theme_studio_colors.dart' show studioColorName;

/// A field's path in theme.json → the name on its control, Chinese then English.
const _fieldNames = <String, (String, String)>{
  'id': ('Theme ID', 'Theme ID'),
  'name': ('Theme name', 'Theme name'),
  'description': ('One-line description', 'Summary'),
  'title': ('Name', 'Name'),
  'title.zh': ('Chinese name', 'Chinese name'),
  'title.en': ('English name', 'English name'),
  'tags': ('Tags', 'Tags'),
  'tag': ('Tags', 'Tag'),
  'author': ('Author', 'Author'),
  'license': ('License', 'License'),
  'source': ('Source link', 'Source link'),
  'palette.seed': ('Primary color', 'Accent'),
  'palette.seedDark': ('Primary color in dark mode', 'Accent in dark mode'),
  'palette.tintHue': ('Hue that the background and text lean toward', 'Tint of backgrounds and text'),
  'palette.tintChroma': ('How saturated the hue is', 'Tint strength'),
  'palette.glowOpacity': ('Glow strength', 'Glow strength'),
  'surfaces.preset': ('Material', 'Material'),
  'surfaces.chromeBlur': ('Top bar blur', 'Top bar blur'),
  'surfaces.sheetBlur': ('Panel blur', 'Sheet blur'),
  'surfaces.cardOpacity': ('Card opacity', 'Card opacity'),
  'surfaces.pillOpacity': ('Pill opacity', 'Pill opacity'),
  'surfaces.hairlineWidth': ('Material outline width', 'Edge width'),
  'surfaces.rimOpacity': ('Edge highlight', 'Edge highlight'),
  'surfaces.shadowOpacity': ('Shadow', 'Shadow'),
  'surfaces.backdropImage': ('Background image', 'Backdrop'),
  'surfaces.backdropOpacity': ('Background image opacity', 'Backdrop opacity'),
  'surfaces.backdropRepeat': ('Tile small images', 'Tile the image'),
  'surfaces.backdropAnimate': ('Keep animated images playing', 'Keep animated images playing'),
  'surfaces.backdropBlur': ('Background image blur', 'Backdrop blur'),
  'surfaces.backdropAlign': ('Background image alignment', 'Backdrop alignment'),
  'surfaces.pattern': ('Background texture', 'Backdrop pattern'),
  'surfaces.patternOpacity': ('Texture strength', 'Pattern strength'),
  'surfaces.patternScale': ('Texture density', 'Pattern spacing'),
  'surfaces.glowLayout': ('Glow position', 'Glow position'),
  'surfaces.backdropGradient': ('Background gradient direction', 'Backdrop gradient'),
  'typography.uiFont': ('UI font', 'Interface font'),
  'typography.readingFont': ('Reply font', 'Reply font'),
  'typography.headingFont': ('Heading font', 'Heading font'),
  'typography.codeFont': ('Code font', 'Code font'),
  'typography.readingScale': ('Reply font size', 'Reply size'),
  'typography.readingLineHeight': ('Reply line spacing', 'Reply line spacing'),
  'typography.readingLetterSpacing': ('Reply letter spacing', 'Reply letter spacing'),
  'typography.headingScale': ('Heading font size', 'Heading size'),
  'typography.headingLetterSpacing': ('Heading letter spacing', 'Heading letter spacing'),
  'typography.headingWeight': ('Heading weight', 'Heading weight'),
  'typography.codeScale': ('Code font size', 'Code size'),
  'shapes.cornerScale': ('Overall corner radius', 'Overall roundness'),
  'shapes.cornerStyle': ('Corner style', 'Corner style'),
  'shapes.bubbleCorners': ('Bubble corners', 'Bubble corners'),
  'shapes.bubbleRadius': ('Bubble corner radius', 'Bubble radius'),
  'shapes.cardRadius': ('Card corner radius', 'Card radius'),
  'shapes.codeRadius': ('Code block corner radius', 'Code block radius'),
  'shapes.composerRadius': ('Input field corner radius', 'Composer radius'),
  'shapes.bubblePadH': ('Bubble horizontal padding', 'Bubble side padding'),
  'shapes.bubblePadV': ('Bubble vertical padding', 'Bubble top and bottom padding'),
  'shapes.bubbleMaxWidth': ('Bubble max width', 'Bubble max width'),
  'shapes.borderWidth': ('Outline width', 'Border width'),
  'shapes.turnGap': ('Between turns', 'Between turns'),
  'shapes.inTurnGap': ('Between messages in the same turn', 'Within a turn'),
  'shapes.gutter': ('Page side margins', 'Side margin'),
  'components.headerStyle': ('Top bar', 'Top bar'),
  'components.composerStyle': ('Input field', 'Composer'),
  'components.sendButtonStyle': ('Send button', 'Send button'),
  'components.sendButtonShape': ('Send button shape', 'Send button shape'),
  'components.userBubbleStyle': ('My messages', 'My messages'),
  'components.assistantStyle': ('Assistant replies', 'Replies'),
  'components.codeBlockStyle': ('Code block', 'Code blocks'),
  'components.codeHeaderStyle': ('Code block title bar', 'Code block header'),
  'components.turnDivider': ('Divider between turns', 'Divider between turns'),
  'components.headingStyle': ('Headings in replies', 'Headings in replies'),
  'components.bulletStyle': ('List bullets', 'List bullets'),
  'components.headerTitleFont': ('Which font the top bar title uses', 'Top bar title font'),
  'components.suggestionCardStyle': ('Suggestion card style', 'Suggestion card style'),
  'components.useReadingFontForReply': ('Reply body uses the reply font', 'Use the reply font for replies'),
  'components.userLabel': ('My label', 'My label'),
  'components.assistantLabel': ('Assistant label', 'Assistant label'),
  'components.composerHint': ('Input field hint', 'Composer hint'),
  'components.assistantAvatar': ('Assistant avatar', 'Assistant avatar'),
  'components.userAvatar': ('My avatar', 'My avatar'),
  'emptyState.layout': ('Layout of the new chat page', 'New chat layout'),
  'emptyState.heroStyle': ('Key visual', 'Hero'),
  'emptyState.heroImage': ('Key visual image', 'Hero image'),
  'emptyState.heroGlyph': ('Text on the key visual', 'Hero characters'),
  'emptyState.heroScale': ('Key visual size', 'Hero size'),
  'emptyState.greeting': ('Greeting', 'Greeting'),
  'emptyState.subtitle': ('Subtitle', 'Subtitle'),
  'emptyState.useReadingFontForGreeting': ('Greeting uses the reply font', 'Use the reply font for the greeting'),
  'emptyState.showConnectedSubtitle': ('Show subtitle once connected', 'Show the subtitle once connected'),
  'emptyState.suggestionsDisplay': ('Suggestion cards', 'Suggestions'),
};

/// The control's name for [path], or null when no control edits it.
String? _fieldName(String path, bool english) {
  String? pick((String, String)? names) => names == null ? null : (english ? names.$2 : names.$1);
  if (pick(_fieldNames[path]) case final name?) return name;
  for (final (mode, zh, en) in const [('light', 'Light', 'Light'), ('dark', 'Dark', 'Dark')]) {
    final prefix = 'palette.$mode.';
    if (!path.startsWith(prefix)) continue;
    final color = studioColorName(path.substring(prefix.length), english: english);
    return color == null ? null : '${english ? en : zh} · $color';
  }
  // One half of a text the pack supplies in two languages.
  for (final (suffix, zh, en) in const [('.zh', 'Chinese', 'Chinese'), ('.en', 'English', 'English')]) {
    if (!path.endsWith(suffix)) continue;
    final base = pick(_fieldNames[path.substring(0, path.length - suffix.length)]);
    return base == null ? null : (english ? '$base ($en)' : '$base（$zh）');
  }
  return null;
}

String _plain(String number) => number.replaceFirst(RegExp(r'\.0$'), '');

/// [message] from the pack parser, said the way the studio's controls are labelled. A message in a form this
/// does not know comes back as it was.
String studioProblemText(String message) {
  final english = AppLocale.isEnglish;
  final unknown = RegExp(r'^Unknown theme\.json field: (.+)$').firstMatch(message);
  if (unknown != null) {
    return english ? 'There is no field called "${unknown[1]}".' : '不认识「${unknown[1]}」这一项。';
  }
  final text = message.startsWith('theme.json ') ? message.substring('theme.json '.length) : message;
  final space = text.indexOf(' ');
  if (space <= 0) return message;
  final path = text.substring(0, space);
  final rule = text.substring(space + 1);
  final known = _fieldName(path, english);
  if (english) return known == null ? message : '$known $rule';
  final name = '「${known ?? path}」';
  final range = RegExp(r'between (\S+) and (\S+)$').firstMatch(rule);
  if (rule.startsWith('must be between ') && range != null) {
    return '$name要在 ${_plain(range[1]!)} 到 ${_plain(range[2]!)} 之间。';
  }
  if (rule.startsWith('must be a multiple of 100') && range != null) {
    return '$name要填 ${range[1]} 到 ${range[2]} 之间的整百数。';
  }
  if (rule.startsWith('is not supported') || rule.startsWith('is not a supported')) return '$name这一项不认识。';
  if (rule == 'is invalid') return '$name填得不对。';
  if (rule.startsWith('must be #RRGGBB')) return '$name的颜色要写成 #RRGGBB。';
  if (rule.contains('or a local ')) return '$name要选一种自带的字体，或者包里的字体文件。';
  if (rule.startsWith('must be a local ')) return '$name要选一个包里的文件。';
  if (rule.startsWith('is required when ')) return '$name还没填。';
  if (rule == 'must be a boolean') return '$name只能是 true 或 false。';
  if (rule == 'must be an object' || rule == 'must be a string') return '$name的写法不对。';
  if (rule == 'needs zh or en') return '$name的中文和英文至少要填一个。';
  final length = RegExp(r'^must be (?:non-empty up to|1 to) (\d+) char').firstMatch(rule);
  if (length != null) return '$name要填 1 到 ${length[1]} 个字。';
  return switch (path) {
    'id' => 'Theme ID may only use lowercase letters, digits and hyphens, up to 40 characters.',
    'tags' when rule.contains('unique') => 'Tags cannot repeat.',
    'tags' => 'At most 8 tags.',
    'source' => 'The source link must start with https://.',
    _ => message,
  };
}
