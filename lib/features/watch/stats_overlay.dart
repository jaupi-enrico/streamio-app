import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

/// What libmpv is actually playing and how healthy the connection is.
class StatsOverlay extends StatefulWidget {
  const StatsOverlay({super.key, required this.player});

  final Player player;

  @override
  State<StatsOverlay> createState() => _StatsOverlayState();
}

class _StatsOverlayState extends State<StatsOverlay> {
  Timer? _timer;
  List<(String, String)> _rows = const [];

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _read());
    _read();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _read() async {
    final platform = widget.player.platform;
    if (platform is! NativePlayer) return;

    Future<String> get(String name) async {
      try {
        return await platform.getProperty(name);
      } catch (_) {
        return '';
      }
    }

    String rate(String value, [int bitsPerUnit = 1]) {
      final bits = (double.tryParse(value) ?? 0) * bitsPerUnit;
      if (bits <= 0) return '—';
      return bits >= 1000000
          ? '${(bits / 1000000).toStringAsFixed(1)} Mb/s'
          : '${(bits / 1000).round()} kb/s';
    }

    final width = await get('video-params/w');
    final height = await get('video-params/h');
    final videoRate = await get('video-bitrate');
    // Bytes per second.
    final download = await get('cache-speed');
    final buffer = double.tryParse(await get('demuxer-cache-duration'));
    final dropped = await get('frame-drop-count');
    final decoder = await get('hwdec-current');
    final audio = widget.player.state.track.audio;
    if (!mounted) return;

    setState(() => _rows = [
          ('Resolution', width.isEmpty ? '—' : '$width×$height'),
          ('Video bitrate', rate(videoRate)),
          ('Connection', rate(download, 8)),
          ('Buffer', buffer == null ? '—' : '${buffer.toStringAsFixed(1)} s'),
          ('Dropped frames', dropped.isEmpty ? '—' : dropped),
          ('Decoder', decoder.isEmpty || decoder == 'no' ? 'software' : decoder),
          ('Audio', audio.title ?? audio.language ?? '—'),
          ('Speed', '${widget.player.state.rate}×'),
        ]);
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (label, value) in _rows)
                Text('$label: $value',
                    style: const TextStyle(color: Colors.white, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
