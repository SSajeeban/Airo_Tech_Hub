import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

import 'voice_message_player.dart';

class VoiceRecordingScreen extends StatefulWidget {
  const VoiceRecordingScreen({super.key});

  @override
  State<VoiceRecordingScreen> createState() => _VoiceRecordingScreenState();
}

class _VoiceRecordingScreenState extends State<VoiceRecordingScreen> {
  final AudioRecorder _recorder = AudioRecorder();
  final BytesBuilder _buffer = BytesBuilder();

  StreamSubscription<Uint8List>? _subscription;
  Timer? _timer;

  bool _recording = false;
  bool _busy = false;

  int _seconds = 0;
  Uint8List? _audio;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _startRecording();
    });
  }

  Future<void> _startRecording() async {
    if (_busy || _recording) return;

    setState(() => _busy = true);

    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) {
          _showError('Microphone permission required');
        }
        return;
      }

      if (!mounted) return;

      _buffer.clear();

      final stream = await _recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
        ),
      );

      if (!mounted) return;

      _subscription = stream.listen((bytes) => _buffer.add(bytes));

      setState(() {
        _audio = null;
        _seconds = 0;
        _recording = true;
      });

      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;

        setState(() => _seconds++);

        if (_seconds >= 120) {
          _stopRecording();
        }
      });
    } catch (_) {
      if (mounted) {
        _showError('Could not start recording');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _stopRecording() async {
    if (!_recording || _busy) return;

    setState(() => _busy = true);
    _timer?.cancel();

    try {
      await _recorder.stop();
      await _subscription?.cancel();
      _subscription = null;

      final pcm = _buffer.takeBytes();

      if (!mounted) return;

      if (pcm.isEmpty) {
        _showError('No audio recorded');
        return;
      }

      setState(() {
        _audio = _createWav(pcm);
      });
    } catch (_) {
      if (mounted) {
        _showError('Could not stop recording');
      }
    } finally {
      if (mounted) {
        setState(() {
          _recording = false;
          _busy = false;
        });
      }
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

  void _showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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

    return Scaffold(
      appBar: AppBar(title: const Text('Voice message')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 48,
                  backgroundColor: _recording ? Colors.red : teal,
                  child: Icon(
                    _recording ? Icons.mic : Icons.mic_none,
                    color: Colors.white,
                    size: 48,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  _duration,
                  style: const TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _recording
                      ? 'Recording...'
                      : _audio != null
                      ? 'Preview voice message'
                      : 'Preparing microphone...',
                ),
                const SizedBox(height: 24),
                if (_audio != null) ...[
                  VoiceMessagePlayer(key: ObjectKey(_audio), bytes: _audio!),
                  const SizedBox(height: 24),
                ],
                if (_busy)
                  const CircularProgressIndicator()
                else if (_recording)
                  FilledButton.icon(
                    onPressed: _stopRecording,
                    icon: const Icon(Icons.stop),
                    label: const Text('Stop recording'),
                  )
                else if (_audio == null)
                  FilledButton.icon(
                    onPressed: _startRecording,
                    icon: const Icon(Icons.mic),
                    label: const Text('Retry recording'),
                  )
                else
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _startRecording,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Record again'),
                      ),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(context, _audio);
                        },
                        icon: const Icon(Icons.send),
                        label: const Text('Send'),
                      ),
                    ],
                  ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: _busy ? null : () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
