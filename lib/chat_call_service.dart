import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

class ChatCallService {
  final RTCVideoRenderer localRenderer = RTCVideoRenderer();

  MediaStream? _localStream;

  bool _initialized = false;
  bool _microphoneEnabled = true;
  bool _cameraEnabled = true;
  bool _speakerEnabled = false;

  bool get microphoneEnabled => _microphoneEnabled;
  bool get cameraEnabled => _cameraEnabled;
  bool get speakerEnabled => _speakerEnabled;

  MediaStream? get localStream => _localStream;

  Future<void> initialize({required bool isVideoCall}) async {
    if (_initialized) return;

    try {
      await localRenderer.initialize();
      _initialized = true;

      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': isVideoCall
            ? {'facingMode': 'user', 'width': 640, 'height': 480}
            : false,
      });

      _microphoneEnabled = true;
      _cameraEnabled = isVideoCall;

      localRenderer.muted = true;
      localRenderer.srcObject = _localStream;
    } catch (_) {
      await dispose();
      rethrow;
    }
  }

  void toggleMicrophone() {
    final stream = _localStream;

    if (stream == null) return;

    _microphoneEnabled = !_microphoneEnabled;

    for (final track in stream.getAudioTracks()) {
      track.enabled = _microphoneEnabled;
    }
  }

  void toggleCamera() {
    final stream = _localStream;

    if (stream == null || stream.getVideoTracks().isEmpty) {
      return;
    }

    _cameraEnabled = !_cameraEnabled;

    for (final track in stream.getVideoTracks()) {
      track.enabled = _cameraEnabled;
    }
  }

  Future<void> switchCamera() async {
    final stream = _localStream;

    if (stream == null || stream.getVideoTracks().isEmpty) {
      return;
    }

    await Helper.switchCamera(stream.getVideoTracks().first);
  }

  Future<void> toggleSpeaker() async {
    if (kIsWeb) {
      throw UnsupportedError(
        'Speaker switching is unavailable in this web implementation',
      );
    }

    final nextValue = !_speakerEnabled;

    await Helper.setSpeakerphoneOn(nextValue);

    _speakerEnabled = nextValue;
  }

  Future<void> dispose() async {
    final stream = _localStream;
    _localStream = null;

    if (_initialized) {
      localRenderer.srcObject = null;
    }

    if (stream != null) {
      for (final track in stream.getTracks()) {
        await track.stop();
      }

      await stream.dispose();
    }

    if (_initialized) {
      _initialized = false;
      await localRenderer.dispose();
    }
  }
}
