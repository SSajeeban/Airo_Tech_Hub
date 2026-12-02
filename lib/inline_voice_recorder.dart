import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

class InlineVoiceRecorder extends StatefulWidget {
  final ValueChanged<Uint8List> onSend;
  final VoidCallback onCancel;

  const InlineVoiceRecorder({
    super.key,
    required this.onSend,
    required this.onCancel,
  });

  @override
  State<InlineVoiceRecorder> createState() => _InlineVoiceRecorderState();
}

class _InlineVoiceRecorderState extends State<InlineVoiceRecorder> {
  final _recorder = AudioRecorder();
  final _buffer = BytesBuilder();

  StreamSubscription<Uint8List>? _subscription;

  Timer? _timer;

  bool _recording = false;
  bool _paused = false;
  bool _busy = true;

  int _seconds = 0;

  final List<double> _levels = List.filled(32, 4.0);

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _startRecording();
    });
  }

  void _showError(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _startRecording() async {
    try {
      if (!await _recorder.hasPermission()) {
        if (!mounted) return;

        _showError('Microphone permission required');
        widget.onCancel();
        return;
      }

      if (!mounted) return;

      final stream = await _recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
          autoGain: true,
          echoCancel: true,
          noiseSuppress: false,
          streamBufferSize: 1024,
        ),
      );

      if (!mounted) return;

      _subscription = stream.listen(
        (bytes) {
          _buffer.add(bytes);

          if (!mounted || _paused || bytes.length < 2) return;

          final data = ByteData.sublistView(bytes);
          double peak = 0;

          for (int i = 0; i + 1 < bytes.length; i += 2) {
            final sample = data.getInt16(i, Endian.little).abs() / 32768.0;

            if (sample > peak) {
              peak = sample;
            }
          }

          final level = (peak * 4).clamp(0.0, 1.0).toDouble();

          setState(() {
            _levels.removeAt(0);
            _levels.add(4 + level * 30);
          });

          debugPrint('MIC: bytes=${bytes.length}, peak=$peak');
        },
        onError: (Object error) {
          if (!mounted) return;
          _showError('Recording failed');
          widget.onCancel();
        },
      );

      setState(() {
        _recording = true;
        _busy = false;
      });

      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _paused || _busy) return;

        setState(() => _seconds++);

        if (_seconds >= 120) {
          _pauseOrResume();
        }
      });
    } catch (_) {
      if (!mounted) return;

      _showError('Could not start recording');
      widget.onCancel();
    }
  }

  Future<void> _pauseOrResume() async {
    if (_busy || !_recording) return;

    if (_paused && _seconds >= 120) {
      _showError('Maximum recording duration is 2 minutes');
      return;
    }

    setState(() => _busy = true);

    try {
      if (_paused) {
        await _recorder.resume();
      } else {
        await _recorder.pause();
      }

      if (mounted) {
        setState(() => _paused = !_paused);
      }
    } catch (_) {
      _showError('Could not pause or resume recording');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _finish({required bool send}) async {
    if (_busy || !_recording) return;

    setState(() => _busy = true);

    _timer?.cancel();

    try {
      await _recorder.stop();
      await _subscription?.cancel();

      _subscription = null;

      final pcm = _buffer.takeBytes();

      if (!mounted) return;

      if (send && pcm.isNotEmpty) {
        widget.onSend(_createWav(pcm));
      } else {
        if (send) _showError('No audio recorded');

        widget.onCancel();
      }
    } catch (_) {
      if (!mounted) return;

      _showError('Could not finish recording');
      widget.onCancel();
    }
  }

  Uint8List _createWav(Uint8List pcm) {
    final header = ByteData(44);

    void writeText(int offset, String value) {
      for (int i = 0; i < value.length; i++) {
        header.setUint8(offset + i, value.codeUnitAt(i));
      }
    }

    writeText(0, 'RIFF');
    header.setUint32(4, 36 + pcm.length, Endian.little);
    writeText(8, 'WAVE');
    writeText(12, 'fmt ');
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, 1, Endian.little);
    header.setUint32(24, 16000, Endian.little);
    header.setUint32(28, 32000, Endian.little);
    header.setUint16(32, 2, Endian.little);
    header.setUint16(34, 16, Endian.little);
    writeText(36, 'data');
    header.setUint32(40, pcm.length, Endian.little);

    return Uint8List.fromList([...header.buffer.asUint8List(), ...pcm]);
  }

  String get _duration {
    final minutes = _seconds ~/ 60;
    final seconds = (_seconds % 60).toString().padLeft(2, '0');

    return '$minutes:$seconds';
  }

  @override
  void dispose() {
    _timer?.cancel();
    _subscription?.cancel();

    _recorder.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const teal = Color(0xFF1B9A85);
    final colors = Theme.of(context).colorScheme;

    return Container(
      color: colors.surface,
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.circle,
                size: 10,
                color: _paused ? colors.onSurfaceVariant : Colors.red,
              ),
              const SizedBox(width: 8),
              Text(
                _duration,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: Row(
                    children: _levels.map((level) {
                      return Expanded(
                        child: Center(
                          child: Container(
                            width: 3,
                            height: level,
                            decoration: BoxDecoration(
                              color: colors.onSurfaceVariant,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: 'Delete recording',
                color: Colors.red,
                icon: const Icon(Icons.delete_outline, size: 28),
                onPressed: _busy ? null : () => _finish(send: false),
              ),
              if (_busy)
                const CircularProgressIndicator()
              else
                TextButton.icon(
                  onPressed: _pauseOrResume,
                  icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
                  label: Text(_paused ? 'Resume' : 'Pause'),
                ),
              Material(
                color: teal,
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: 'Send voice message',
                  color: Colors.white,
                  icon: const Icon(Icons.send_rounded),
                  onPressed: _busy ? null : () => _finish(send: true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
