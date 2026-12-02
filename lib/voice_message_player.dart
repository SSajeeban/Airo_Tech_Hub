import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';

class VoiceMessagePlayer extends StatefulWidget {
  final Uint8List bytes;

  const VoiceMessagePlayer({super.key, required this.bytes});

  @override
  State<VoiceMessagePlayer> createState() => _VoiceMessagePlayerState();
}

class _VoiceMessagePlayerState extends State<VoiceMessagePlayer> {
  final AudioPlayer _player = AudioPlayer();

  bool _playing = false;
  bool _loaded = false;
  bool _busy = false;

  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;

  @override
  void initState() {
    super.initState();

    if (widget.bytes.length >= 44) {
      final data = ByteData.sublistView(widget.bytes);
      final byteRate = data.getUint32(28, Endian.little);
      final audioLength = data.getUint32(40, Endian.little);

      if (byteRate > 0) {
        _duration = Duration(
          milliseconds: (audioLength * 1000 / byteRate).round(),
        );
      }
    }

    _player.onDurationChanged.listen((duration) {
      if (!mounted) return;
      setState(() => _duration = duration);
    });

    _player.onPositionChanged.listen((position) {
      if (!mounted) return;
      setState(() => _position = position);
    });

    _player.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() {
        _playing = state == PlayerState.playing;
      });
    });

    _player.onPlayerComplete.listen((_) {
      if (!mounted) return;
      setState(() {
        _playing = false;
        _loaded = false;
        _position = Duration.zero;
      });
    });
  }

  Future<void> _togglePlayback() async {
    if (_busy) return;

    setState(() => _busy = true);

    try {
      if (_playing) {
        await _player.pause();
      } else if (_loaded) {
        await _player.resume();
      } else {
        await _player.play(BytesSource(widget.bytes, mimeType: 'audio/wav'));

        _loaded = true;
      }
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not play voice message')),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  String _formatDuration(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');

    return '$minutes:$seconds';
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const teal = Color(0xFF1B9A85);

    final maximum = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds.toDouble()
        : 1.0;

    return SizedBox(
      width: 250,
      child: Row(
        children: [
          IconButton(
            tooltip: _playing ? 'Pause' : 'Play',
            onPressed: _busy ? null : _togglePlayback,
            iconSize: 36,
            color: teal,
            icon: Icon(
              _playing ? Icons.pause_circle_filled : Icons.play_circle_fill,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Slider(
                  activeColor: teal,
                  min: 0,
                  max: maximum,
                  value: _position.inMilliseconds
                      .toDouble()
                      .clamp(0.0, maximum)
                      .toDouble(),
                  onChanged: _loaded && !_busy
                      ? (value) async {
                          await _player.seek(
                            Duration(milliseconds: value.toInt()),
                          );
                        }
                      : null,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    '${_formatDuration(_position)} / '
                    '${_formatDuration(_duration)}',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.mic, color: teal, size: 24),
        ],
      ),
    );
  }
}
