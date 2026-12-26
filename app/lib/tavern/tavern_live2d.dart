// Expression helpers for tavern characters and visual-novel backdrops.

/// What the stage does for one page of the story ([type], [args] for
/// `stage.command`): listening while you speak; for hers, her mouth moving
/// about as long as reading it aloud takes, and a feeling the words make plain.
List<(String, Map<String, Object?>)> tavernStageCues({required bool you, required String text, String? marker}) {
  if (you) {
    return const [
      ('mood', {'mood': 'listening'}),
    ];
  }
  return [
    const ('mood', {'mood': 'idle'}),
    ('say', {'chars': text.runes.length}),
    // A marker ([表情:x]) first: one of the stage's feelings by name, or the
    // feeling its word names; else what the words show.
    if ((marker == null
                ? null
                : (_emotionWords.containsKey(marker.toLowerCase()) ? marker.toLowerCase() : tavernEmotionIn(marker))) ??
            tavernEmotionIn(text)
        case final emotion?)
      ('emotion', {'name': emotion}),
  ];
}

/// The feeling a paragraph names first, as one of the stage's emotions; null
/// when it names none. Words for a cold or bitter smile don't count as happy.
String? tavernEmotionIn(String text) {
  final plain = text.replaceAll(RegExp('冷笑|嘲笑|苦笑|讥笑|干笑|皮笑肉不笑|sneer', caseSensitive: false), '');
  int? first;
  String? found;
  for (final MapEntry(key: emotion, value: words) in _emotionWords.entries) {
    final at = RegExp(words, caseSensitive: false).firstMatch(plain)?.start;
    if (at != null && (first == null || at < first)) {
      first = at;
      found = emotion;
    }
  }
  return found;
}

const _emotionWords = {
  'happy': r'笑|开心|高兴|欣喜|雀跃|\bsmil|\blaugh|\bgrin|\bgiggl',
  'shy': r'脸红|害羞|羞涩|红了脸|耳根.{0,2}红|\bblush',
  'surprised': r'惊讶|吃惊|愣住|一愣|诧异|瞪大|\bgasp|\bsurprised|\bstartled',
  'angry': r'生气|愤怒|恼火|发火|怒|\bangry|\bglare',
  'sad': r'哭|泪|难过|伤心|哽咽|\bcr(y|ies|ied)\b|\btears|\bsob',
  'worried': r'担心|不安|紧张|忧虑|\bworr|\bnervous|\banxious',
  'confused': r'疑惑|困惑|歪头|不解|茫然|\bconfus|\bpuzzl|\bfrown',
};
