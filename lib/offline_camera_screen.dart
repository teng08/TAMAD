import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

/// Captures document photos using camera code bundled in the app.
/// The returned files are copied into TAMAD's private library by the caller.
class OfflineCameraScreen extends StatefulWidget {
  const OfflineCameraScreen({super.key, required this.pageLimit});

  final int pageLimit;

  @override
  State<OfflineCameraScreen> createState() => _OfflineCameraScreenState();
}

class _OfflineCameraScreenState extends State<OfflineCameraScreen>
    with WidgetsBindingObserver {
  CameraController? _camera;
  final List<String> _photos = [];
  String? _error;
  bool _capturing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _openCamera();
  }

  Future<void> _openCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw CameraException(
          'NoCamera',
          'This device has no available camera. You can import photos instead.',
        );
      }
      final selected = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        selected,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _camera = controller;
        _error = null;
      });
    } on CameraException catch (error) {
      if (mounted) {
        setState(() => _error = error.description ?? error.code);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _error = 'The camera could not open. Try again or import photos.',
        );
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final camera = _camera;
    if (state == AppLifecycleState.inactive && camera != null) {
      _camera = null;
      camera.dispose();
    } else if (state == AppLifecycleState.resumed && _camera == null) {
      _openCamera();
    }
  }

  Future<void> _capture() async {
    final camera = _camera;
    if (_capturing || camera == null || _photos.length >= widget.pageLimit) {
      return;
    }
    setState(() => _capturing = true);
    try {
      final photo = await camera.takePicture();
      if (mounted) setState(() => _photos.add(photo.path));
    } on CameraException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.description ?? 'Could not take the photo.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    return Scaffold(
      appBar: AppBar(title: const Text('Scan pages offline')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: camera != null && camera.value.isInitialized
                    ? AspectRatio(
                        aspectRatio: camera.value.aspectRatio,
                        child: CameraPreview(camera),
                      )
                    : Padding(
                        padding: const EdgeInsets.all(24),
                        child: _error == null
                            ? const CircularProgressIndicator()
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_error!, textAlign: TextAlign.center),
                                  const SizedBox(height: 12),
                                  FilledButton(
                                    onPressed: _openCamera,
                                    child: const Text('Try again'),
                                  ),
                                ],
                              ),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Column(
                children: [
                  Text(
                    '${_photos.length} of ${widget.pageLimit} pages captured',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Remove last photo',
                        onPressed: _photos.isEmpty
                            ? null
                            : () => setState(() => _photos.removeLast()),
                        icon: const Icon(Icons.undo_rounded),
                      ),
                      const SizedBox(width: 16),
                      FilledButton.icon(
                        onPressed:
                            camera == null ||
                                _capturing ||
                                _photos.length >= widget.pageLimit
                            ? null
                            : _capture,
                        icon: const Icon(Icons.camera_alt_rounded),
                        label: const Text('Capture'),
                      ),
                      const SizedBox(width: 16),
                      FilledButton.tonal(
                        onPressed: _photos.isEmpty
                            ? null
                            : () =>
                                  Navigator.of(context)
                                      .pop(List<String>.of(_photos)),
                        child: const Text('Use pages'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Use the page editor to crop and adjust each photo.',
                    textAlign: TextAlign.center,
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
