import 'package:flutter_test/flutter_test.dart';
import 'package:streamio/core/api/json_mappers.dart';
import 'package:streamio/core/local_media.dart';
import 'package:streamio/core/models/models.dart';
import 'package:streamio/core/preferences.dart';
import 'package:streamio/core/progress_overlay.dart';

HistoryEntry _row(String? label, int seconds, int day, {String id = 'x'}) =>
    HistoryEntry(
      provider: 'p',
      showId: 's',
      episodeId: id,
      episodeLabel: label,
      progressSeconds: seconds,
      watchedAt: DateTime.utc(2026, 1, day),
    );

const _episodes = [
  (id: 'b1', season: 1, episode: 1),
  (id: 'b2', season: 1, episode: 2),
  (id: 'b3', season: 2, episode: 1),
];

void main() {
  group('progress shared with a backup', () {
    test('matches by label, zero-padded or not', () {
      final merged = overlayProgress(
          {}, [_row('S1E2', 10, 1), _row('S02E01', 20, 1)], _episodes);
      expect(merged['b2']!.progressSeconds, 10);
      expect(merged['b3']!.progressSeconds, 20);
    });

    test('the more recently watched side wins', () {
      final own = {'b2': _row('S1E2', 100, 5)};
      expect(
          overlayProgress(own, [_row('S1E2', 10, 1)], _episodes)['b2']!
              .progressSeconds,
          100);
      expect(
          overlayProgress(own, [_row('S1E2', 10, 9)], _episodes)['b2']!
              .progressSeconds,
          10);
    });

    test('falls back to the number only when it is unambiguous', () {
      expect(overlayProgress({}, [_row('S?E2', 10, 1)], _episodes).keys, ['b2']);
      expect(overlayProgress({}, [_row('S?E1', 10, 1)], _episodes), isEmpty);
      expect(overlayProgress({}, [_row(null, 10, 1)], _episodes), isEmpty);
    });

    test('writes the label the web matches on', () {
      expect(episodeCode(1, 2), 'S1E2');
    });
  });

  group('a title served from a backup', () {
    test('keeps the backup ids to play with', () {
      final show = showFromJson({
        'id': 'new',
        'title': 'T',
        'seasons': <dynamic>[],
        'provider': 'backup',
        'fallback': {'fromProvider': 'old', 'fromShowId': '1'},
      })!;
      expect(show.servedFrom, (provider: 'backup', showId: 'new'));
    });

    test('a provider field alone means nothing', () {
      final show =
          showFromJson({'id': '1', 'title': 'T', 'provider': 'whatever'})!;
      expect(show.servedFrom, isNull);
    });
  });

  group('local media extras', () {
    const master = 'https://h/streamio/api/local-media/abc/master.m3u8';

    test('finds subtitle files beside their playlists', () {
      final subs = localSubtitles(
          '#EXTM3U\n#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="subs",'
          'NAME="Italiano",LANGUAGE="it",URI="subs/7.m3u8"\n',
          master);
      expect(subs.single.url,
          'https://h/streamio/api/local-media/abc/subs/7.vtt');
      expect(subs.single.label, 'Italiano');
      expect(isLocalMediaMaster(master), isTrue);
      expect(isLocalMediaMaster('https://cdn/x/master.m3u8'), isFalse);
    });

    test('reads preview cues and picks the covering one', () {
      final cues = parseThumbsVtt(
          'WEBVTT\n\n00:00:00.000 --> 00:00:10.000\n0.jpg#xywh=0,0,160,90\n\n'
          '00:00:10.000 --> 00:00:20.000\n0.jpg#xywh=160,0,160,90\n',
          thumbsUrl(master));
      expect(cues, hasLength(2));
      expect(thumbAt(cues, const Duration(seconds: 12))!.x, 160);
      expect(cues.first.url,
          'https://h/streamio/api/local-media/abc/thumbs/0.jpg');
    });
  });

  group('preferences', () {
    test('default to what the players did before they existed', () {
      const none = Preferences();
      expect(mpvAudioLanguages(none.audioLanguage), isNull);
      expect(none.maxAutoHeight, isNull);
      expect(none.autoplay, isTrue);
      expect(none.seekStep, 5);
      expect(none.controlsTimeout, 3);
    });

    test('ignore a value the setting does not offer', () {
      const prefs = Preferences({
        'autoplay': 'false',
        'seek_step': 7,
        'playback_speed': 1.5,
        'max_auto_quality': '720',
        'preferred_audio_lang': 'it',
      });
      expect(prefs.autoplay, isTrue);
      expect(prefs.seekStep, 5);
      expect(prefs.playbackSpeed, 1.5);
      expect(prefs.maxAutoHeight, 720);
      expect(mpvAudioLanguages(prefs.audioLanguage), 'it,ita');
    });

    test('pick the subtitle track', () {
      const italian = Preferences({'preferred_lang': 'it'});
      expect(preferredSubtitleIndex(['eng', 'ita'], italian), 1);
      expect(preferredSubtitleIndex(['English', 'Italiano'], italian), 1);
      expect(preferredSubtitleIndex(['eng'], italian), 0);
      expect(
          preferredSubtitleIndex(
              ['eng'], const Preferences({'subtitles': false})),
          -1);
    });

    test('pick the starting quality', () {
      const heights = [360, 1080, 720];
      expect(defaultQualityIndex(heights, 'auto'), isNull);
      expect(defaultQualityIndex(heights, 'highest'), 1);
      expect(defaultQualityIndex(heights, '720'), 2);
      expect(defaultQualityIndex([2160, 1080], '480'), 1);
    });

    test('step through the speeds and stop at the ends', () {
      expect(steppedSpeed(1, 1), 1.25);
      expect(steppedSpeed(2, 1), 2);
      expect(steppedSpeed(0.25, -1), 0.25);
    });
  });
}
