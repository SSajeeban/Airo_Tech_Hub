import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

class ChatCameraScreen extends StatefulWidget {
  const ChatCameraScreen({super.key});

  @override
  State<ChatCameraScreen> createState() => _ChatCameraScreenState();
}

class _ChatCameraScreenState extends State<ChatCameraScreen> {
  CameraController? _controller;
  List<CameraDescription> _cameras = [];
  int _cameraIndex = 0;
  XFile? _photo;
  Uint8List? _preview;
  bool _loading = true;
  bool _capturing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    final previous = _controller;
    _controller = null;
    CameraController? next;

    try {
      await previous?.dispose();

      _cameras = await availableCameras();

      if (_cameras.isEmpty) {
        throw StateError('No camera found');
      }

      if (_cameraIndex >= _cameras.length) {
        _cameraIndex = 0;
      }

      if (!mounted) return;

      next = CameraController(
        _cameras[_cameraIndex],
        ResolutionPreset.high,
        enableAudio: false,
      );

      await next.initialize();

      if (!mounted) {
        await next.dispose();
        return;
      }

      setState(() {
        _controller = next;
        _loading = false;
      });
    } catch (error) {
      await next?.dispose();

      if (!mounted) return;

      setState(() {
        _error = 'Could not open camera. Check camera access and permissions.';
        _loading = false;
      });
    }
  }

  Future<void> _capturePhoto() async {
    final controller = _controller;

    if (controller == null || !controller.value.isInitialized || _capturing) {
      return;
    }

    setState(() => _capturing = true);

    try {
      final photo = await controller.takePicture();

      if (await photo.length() > 10 * 1024 * 1024) {
        throw StateError('Photo exceeds 10 MB');
      }

      final bytes = await photo.readAsBytes();

      if (!mounted) return;

      setState(() {
        _photo = photo;
        _preview = bytes;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not capture photo. Maximum size is 10 MB.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _capturing = false);
      }
    }
  }

  void _retakePhoto() {
    setState(() {
      _photo = null;
      _preview = null;
    });
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _loading || _capturing) {
      return;
    }

    _cameraIndex = (_cameraIndex + 1) % _cameras.length;

    await _initializeCamera();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(_photo == null ? 'Camera' : 'Photo preview'),
        actions: [
          if (_photo == null && !_loading && !_capturing && _cameras.length > 1)
            IconButton(
              tooltip: 'Switch camera',
              onPressed: _switchCamera,
              icon: const Icon(Icons.cameraswitch_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: _loading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : _error != null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.no_photography_outlined,
                              color: Colors.white70,
                              size: 48,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white),
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: _initializeCamera,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      )
                    : _preview != null
                    ? Image.memory(_preview!, fit: BoxFit.contain)
                    : controller != null && controller.value.isInitialized
                    ? CameraPreview(controller)
                    : const SizedBox.shrink(),
              ),
            ),
            if (!_loading && _error == null)
              Padding(
                padding: const EdgeInsets.all(24),
                child: _photo == null
                    ? GestureDetector(
                        onTap: _capturing ? null : _capturePhoto,
                        child: Container(
                          width: 76,
                          height: 76,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                          ),
                          child: Container(
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: _capturing
                                ? const Center(
                                    child: CircularProgressIndicator(),
                                  )
                                : null,
                          ),
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _retakePhoto,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retake'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                            ),
                          ),
                          FilledButton.icon(
                            onPressed: () {
                              Navigator.pop(context, _photo);
                            },
                            icon: const Icon(Icons.send_rounded),
                            label: const Text('Send'),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF1B9A85),
                              foregroundColor: Colors.white,
                            ),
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
