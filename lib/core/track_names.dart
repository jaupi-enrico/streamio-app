/// Language codes as media files tag them: two letters, or either of the
/// three-letter forms.
const _languageNames = {
  'en': 'English', 'eng': 'English',
  'it': 'Italian', 'ita': 'Italian',
  'es': 'Spanish', 'spa': 'Spanish',
  'fr': 'French', 'fre': 'French', 'fra': 'French',
  'de': 'German', 'ger': 'German', 'deu': 'German',
  'el': 'Greek', 'gre': 'Greek', 'ell': 'Greek',
  'pt': 'Portuguese', 'por': 'Portuguese',
  'nl': 'Dutch', 'dut': 'Dutch', 'nld': 'Dutch',
  'pl': 'Polish', 'pol': 'Polish',
  'ru': 'Russian', 'rus': 'Russian',
  'ja': 'Japanese', 'jpn': 'Japanese',
  'ko': 'Korean', 'kor': 'Korean',
  'zh': 'Chinese', 'chi': 'Chinese', 'zho': 'Chinese',
  'ar': 'Arabic', 'ara': 'Arabic',
  'tr': 'Turkish', 'tur': 'Turkish',
  'ro': 'Romanian', 'rum': 'Romanian', 'ron': 'Romanian',
  'sv': 'Swedish', 'swe': 'Swedish',
  'da': 'Danish', 'dan': 'Danish',
  'no': 'Norwegian', 'nor': 'Norwegian', 'nob': 'Norwegian',
  'fi': 'Finnish', 'fin': 'Finnish',
  'cs': 'Czech', 'cze': 'Czech', 'ces': 'Czech',
  'hu': 'Hungarian', 'hun': 'Hungarian',
  'he': 'Hebrew', 'heb': 'Hebrew',
  'hi': 'Hindi', 'hin': 'Hindi',
};

/// Menu names for a list of tracks: codes spelled out ("forced-ita" becomes
/// "Italian (forced)"), and repeats numbered so two rows never read the same.
/// Anything unrecognised is left as the file wrote it.
List<String> trackNames(List<String> raw) {
  String name(String value) {
    final forced = value.toLowerCase().startsWith('forced-');
    final code = forced ? value.substring(7) : value;
    final known = _languageNames[code.toLowerCase()];
    if (value == 'auto') return 'Auto';
    if (known == null) return value;
    return forced ? '$known (forced)' : known;
  }

  final seen = <String, int>{};
  return [
    for (final value in raw.map(name))
      (seen[value] = (seen[value] ?? 0) + 1) == 1
          ? value
          : '$value ${seen[value]}',
  ];
}
