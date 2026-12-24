/// The common preferences every account has, with the keys, values, coercion
/// and defaults of `../web/frontend/src/lib/preferences.ts`. They are ordinary
/// rows of the server's key/value store, so a value set on either client is
/// honoured by both.
///
/// The web's `language` is not here: the app is English only.
library;

/// One setting. [options] maps each accepted value to its label; a bool
/// setting has none.
class PrefSpec {
  const PrefSpec(this.key, this.label, this.fallback,
      {this.options, this.description});

  final String key;
  final String label;
  final Object fallback;
  final Map<Object, String>? options;
  final String? description;

  /// Preferences are free-form JSON: only a value this setting actually offers
  /// may take effect.
  Object coerce(Object? value) {
    if (fallback is bool) return value is bool ? value : fallback;
    return options!.containsKey(value) ? value! : fallback;
  }
}

const _languages = <Object, String>{
  '': 'First available',
  'it': 'Italiano',
  'en': 'English',
  'es': 'Español',
  'fr': 'Français',
  'de': 'Deutsch',
  'pt': 'Português',
  'ja': '日本語',
};

// Not const: the speeds are double keys, which a const map refuses.
final kPreferenceGroups = <String, List<PrefSpec>>{
  'Playback': [
    PrefSpec('autoplay', 'Autoplay next episode', true,
        description: 'Start the next episode when one ends.'),
    PrefSpec('auto_skip_intro', 'Skip intros automatically', false,
        description:
            'Jump over intros and recaps when their timestamps are known.'),
    PrefSpec('resume_playback', 'Resume where you left off', true,
        description: 'Off always starts from the beginning.'),
    PrefSpec('playback_speed', 'Default speed', 1, options: {
      0.75: '0.75×',
      1: 'Normal',
      1.25: '1.25×',
      1.5: '1.5×',
      1.75: '1.75×',
      2: '2×',
    }),
    PrefSpec('default_quality', 'Default quality', 'auto', options: {
      'auto': 'Auto',
      'highest': 'Highest',
      '1080': '1080p',
      '720': '720p',
      '480': '480p',
    }),
    PrefSpec('max_auto_quality', 'Maximum automatic quality', 'auto',
        description: 'Caps what Auto picks. You can still choose higher.',
        options: {
          'auto': 'Unlimited',
          '1080': '1080p',
          '720': '720p',
          '480': '480p (data saver)',
        }),
    PrefSpec('preferred_audio_lang', 'Audio language', '', options: _languages),
    PrefSpec('seek_step', 'Arrow key skip', 5,
        description: 'J / L stay at 10s, Shift + arrows at 30s.',
        options: {
          5: '5 seconds',
          10: '10 seconds',
          15: '15 seconds',
          30: '30 seconds',
        }),
    PrefSpec('controls_on_seek', 'Show controls when skipping', true,
        description: 'Off shows only a small indicator.'),
    PrefSpec('controls_timeout', 'Keep player controls visible', 3, options: {
      3: '3 seconds',
      5: '5 seconds',
      10: '10 seconds',
      0: 'Always',
    }),
    PrefSpec('keyboard_shortcuts', 'Single-key player shortcuts', true,
        description: 'Space, arrows, letters and numbers. Esc always works.'),
  ],
  'Subtitles': [
    PrefSpec('subtitles', 'Subtitles on by default', true),
    PrefSpec('preferred_lang', 'Subtitle language', '', options: _languages),
    PrefSpec('caption_size', 'Subtitle size', 'default', options: {
      'small': 'Small',
      'default': 'Default',
      'large': 'Large',
      'xlarge': 'Extra large',
    }),
    PrefSpec('caption_style', 'Subtitle style', 'default', options: {
      'default': 'Default',
      'boxed': 'White on black box',
      'yellow': 'Yellow on black box',
      'outline': 'White with outline, no box',
    }),
  ],
  'Browsing': [
    PrefSpec('show_continue_watching', 'Continue Watching on home', true),
    PrefSpec('hero_autoplay', 'Rotate the home banner', true),
    PrefSpec('episode_layout', 'Episode list', 'auto',
        description: 'Auto switches to the compact grid for very long shows.',
        options: {'auto': 'Auto', 'cards': 'Cards', 'compact': 'Compact'}),
    PrefSpec('hide_spoilers', 'Hide spoilers', false,
        description:
            'Hide the description and picture of episodes not yet watched.'),
    PrefSpec('search_history', 'Remember recent searches', true,
        description: 'Kept on this device only. Turning it off clears it.'),
    PrefSpec('search_sort', 'Default search order', 'relevance', options: {
      'relevance': 'Relevance',
      'title': 'Title',
      'rating': 'Rating',
      'year': 'Year',
    }),
  ],
  'Privacy & social': [
    PrefSpec('share_privacy', 'Who can share with me', 'everyone',
        description: 'Shares from anyone else are refused.',
        options: {
          'everyone': 'Everyone',
          'following': 'People I follow',
          'nobody': 'Nobody',
        }),
  ],
  'Accessibility': [
    PrefSpec('text_size', 'Text size', 'default', options: {
      'default': 'Default',
      'large': 'Large',
      'larger': 'Larger',
      'largest': 'Largest',
    }),
    PrefSpec('readable_font', 'Readable font', false,
        description:
            'Atkinson Hyperlegible, designed for low vision, everywhere.'),
    PrefSpec('high_contrast', 'High contrast', false,
        description: 'Brighter secondary text and stronger borders.'),
    PrefSpec('underline_links', 'Underline links', false),
    PrefSpec('focus_highlight', 'Highlight keyboard focus', false,
        description: 'A thick yellow outline around what has focus.'),
    PrefSpec('reduce_motion', 'Reduce motion', false,
        description: 'Turn off animations and transitions.'),
  ],
};

final Map<String, PrefSpec> kPreferenceSpecs = {
  for (final group in kPreferenceGroups.values)
    for (final spec in group) spec.key: spec,
};

class Preferences {
  const Preferences([this.raw = const {}]);

  /// Everything the server holds, common or custom.
  final Map<String, dynamic> raw;

  Object value(String key) => kPreferenceSpecs[key]!.coerce(raw[key]);
  bool _flag(String key) => value(key) as bool;
  String _text(String key) => value(key) as String;
  num _number(String key) => value(key) as num;

  bool get autoplay => _flag('autoplay');
  bool get autoSkipIntro => _flag('auto_skip_intro');
  bool get resumePlayback => _flag('resume_playback');
  double get playbackSpeed => _number('playback_speed').toDouble();
  String get defaultQuality => _text('default_quality');
  int? get maxAutoHeight => int.tryParse(_text('max_auto_quality'));
  String get audioLanguage => _text('preferred_audio_lang');
  int get seekStep => _number('seek_step').toInt();
  bool get controlsOnSeek => _flag('controls_on_seek');
  int get controlsTimeout => _number('controls_timeout').toInt();
  bool get keyboardShortcuts => _flag('keyboard_shortcuts');
  bool get subtitles => _flag('subtitles');
  String get subtitleLanguage => _text('preferred_lang');
  String get captionSize => _text('caption_size');
  String get captionStyle => _text('caption_style');
  bool get showContinueWatching => _flag('show_continue_watching');
  bool get heroAutoplay => _flag('hero_autoplay');
  String get episodeLayout => _text('episode_layout');
  bool get hideSpoilers => _flag('hide_spoilers');
  bool get searchHistory => _flag('search_history');
  String get searchSort => _text('search_sort');
  String get textSize => _text('text_size');
  bool get readableFont => _flag('readable_font');
  bool get highContrast => _flag('high_contrast');
  bool get underlineLinks => _flag('underline_links');
  bool get focusHighlight => _flag('focus_highlight');
  bool get reduceMotion => _flag('reduce_motion');

  /// The factor `text_size` puts on every piece of text.
  double get textScale => const {
        'default': 1.0,
        'large': 1.125,
        'larger': 1.25,
        'largest': 1.375,
      }[textSize]!;
}

/// The three-letter spellings a stream may tag a language with.
const _threeLetter = {
  'it': ['ita'],
  'en': ['eng'],
  'es': ['spa'],
  'fr': ['fre', 'fra'],
  'de': ['ger', 'deu'],
  'pt': ['por'],
  'ja': ['jpn'],
};

/// libmpv's `alang` value, or null to leave the file's own default alone.
String? mpvAudioLanguages(String language) => language.isEmpty
    ? null
    : [language, ...?_threeLetter[language]].join(',');

/// Whether a track tagged [tag] (or only labelled with it, as local subtitle
/// files are) is in [language].
bool matchesLanguage(String? tag, String language) {
  if (language.isEmpty || tag == null) return false;
  final value = tag.toLowerCase();
  if (value.startsWith(language)) return true;
  if (_threeLetter[language]?.any(value.startsWith) ?? false) return true;
  final label = '${_languages[language]}'.toLowerCase();
  return value.startsWith(label);
}

/// Which subtitle track a new stream starts on: -1 for off, else the first in
/// the preferred language, else [fallback].
int preferredSubtitleIndex(List<String?> tags, Preferences prefs,
    [int fallback = 0]) {
  if (!prefs.subtitles || tags.isEmpty) return -1;
  final index =
      tags.indexWhere((t) => matchesLanguage(t, prefs.subtitleLanguage));
  return index >= 0 ? index : fallback;
}

/// The index to pin for `default_quality`, or null to leave the choice alone.
/// A height picks the tallest rendition not above it, else the shortest one.
int? defaultQualityIndex(List<int> heights, String want) {
  if (want == 'auto' || heights.length < 2) return null;
  final cap = int.tryParse(want);
  var best = -1;
  var shortest = 0;
  for (var i = 0; i < heights.length; i++) {
    if (heights[i] < heights[shortest]) shortest = i;
    final fits = cap == null || heights[i] <= cap;
    if (fits && (best < 0 || heights[i] > heights[best])) best = i;
  }
  return best < 0 ? shortest : best;
}

/// The speeds the player steps through, as the web's `SPEED_STEPS`.
const kSpeedSteps = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

double steppedSpeed(double current, int direction) {
  var from = kSpeedSteps.indexWhere((s) => (s - current).abs() < 0.01);
  if (from < 0) from = kSpeedSteps.indexOf(1.0);
  return kSpeedSteps[(from + direction).clamp(0, kSpeedSteps.length - 1)];
}
