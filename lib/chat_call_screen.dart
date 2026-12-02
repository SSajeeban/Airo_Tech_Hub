import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_call_service.dart';

class ChatCallScreen extends StatefulWidget {
  final String contactName;
  final bool isVideoCall;

  const ChatCallScreen({
    super.key,
    required this.contactName,
    required this.isVideoCall,
  });

  @override
  State<ChatCallScreen> createState() => _ChatCallScreenState();
}

class _ChatCallScreenState extends State<ChatCallScreen> {
  final ChatCallService _service = ChatCallService();

  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      await _service.initialize(isVideoCall: widget.isVideoCall);

      if (!mounted) {
        await _service.dispose();
        return;
      }

      setState(() => _loading = false);
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error =
            'Could not access camera or microphone. '
            'Please check permissions.';
      });
    }
  }

  void _toggleMicrophone() {
    setState(() {
      _service.toggleMicrophone();
    });
  }

  void _toggleCamera() {
    setState(() {
      _service.toggleCamera();
    });
  }

  Future<void> _switchCamera() async {
    if (_busy) return;

    setState(() => _busy = true);

    try {
      await _service.switchCamera();
    } catch (_) {
      if (mounted) {
        _showError('Could not switch camera');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _toggleSpeaker() async {
    if (_busy) return;

    setState(() => _busy = true);

    try {
      await _service.toggleSpeaker();
    } catch (_) {
      if (mounted) {
        _showError('Speaker switching is unavailable');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    if (!_loading) {
      _service.dispose();
    }
    super.dispose();
  }

  Widget _controlButton({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    Color background = const Color(0xFF354449),
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: background,
          shape: const CircleBorder(),
          child: IconButton(
            tooltip: label,
            onPressed: onPressed,
            iconSize: 26,
            color: Colors.white,
            disabledColor: Colors.white38,
            constraints: const BoxConstraints.tightFor(width: 58, height: 58),
            icon: Icon(icon),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildAvatar() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 58,
          backgroundColor: const Color(0xFF1B9A85),
          child: Text(
            widget.contactName.isEmpty
                ? '?'
                : widget.contactName[0].toUpperCase(),
            style: const TextStyle(color: Colors.white, fontSize: 42),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          widget.contactName,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Local media preview',
          style: TextStyle(color: Colors.white70),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101918),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101918),
        foregroundColor: Colors.white,
        title: Text(widget.isVideoCall ? 'Video call' : 'Audio call'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Preview mode - not connected to another user',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF1B9A85),
                      ),
                    )
                  : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    )
                  : widget.isVideoCall && _service.cameraEnabled
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        RTCVideoView(
                          _service.localRenderer,
                          mirror: true,
                          objectFit: RTCVideoViewObjectFit
                              .RTCVideoViewObjectFitContain,
                        ),
                        const Positioned(
                          top: 12,
                          left: 12,
                          child: Text(
                            'You',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ],
                    )
                  : Center(child: _buildAvatar()),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 18,
                runSpacing: 20,
                children: [
                  if (!_loading && _error == null) ...[
                    _controlButton(
                      icon: _service.microphoneEnabled
                          ? Icons.mic
                          : Icons.mic_off,
                      label: _service.microphoneEnabled ? 'Mute' : 'Unmute',
                      onPressed: _toggleMicrophone,
                    ),
                    if (widget.isVideoCall) ...[
                      _controlButton(
                        icon: _service.cameraEnabled
                            ? Icons.videocam
                            : Icons.videocam_off,
                        label: _service.cameraEnabled
                            ? 'Camera off'
                            : 'Camera on',
                        onPressed: _toggleCamera,
                      ),
                      _controlButton(
                        icon: Icons.cameraswitch_outlined,
                        label: 'Switch',
                        onPressed: _busy || !_service.cameraEnabled
                            ? null
                            : _switchCamera,
                      ),
                    ],
                    if (!kIsWeb)
                      _controlButton(
                        icon: _service.speakerEnabled
                            ? Icons.volume_up
                            : Icons.volume_down,
                        label: 'Speaker',
                        onPressed: _busy ? null : _toggleSpeaker,
                      ),
                  ],
                  _controlButton(
                    icon: Icons.call_end,
                    label: 'End',
                    background: const Color(0xFFDC3535),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
