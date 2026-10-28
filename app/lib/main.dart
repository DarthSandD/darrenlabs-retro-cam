import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:image/image.dart' as img;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:video_player/video_player.dart';

import 'camera_icons.dart';
import 'filters.dart';
import 'spring.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
  // Ask Android for the highest display mode (e.g. 120 Hz) when the device
  // supports it. Without this, some phones keep Flutter apps at 60 Hz.
  // No-op on devices without a higher mode, and safe to ignore failures.
  try {
    await FlutterDisplayMode.setHighRefreshRate();
  } catch (_) {}
  runApp(const RetroCamApp());
}

class RetroCamApp extends StatelessWidget {
  const RetroCamApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Camellia',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        fontFamily: 'Inter',
        colorScheme: ColorScheme.dark(primary: Colors.amber.shade300, secondary: Colors.amber.shade200),
        scaffoldBackgroundColor: Colors.black,
      ),
      home: const ViewfinderPage(filter: RetroFilter.classicSLR),
    );
  }
}

Future<Directory> _galleryDir() async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory('${docs.path}/retro_cam');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

const _categories = ['Vintage 135', 'Vintage 120', 'Inst collection', 'Digital', 'Video looks'];

Uint8List _samplePhotoBytes() {
  final image = img.Image(width: 256, height: 256, numChannels: 4);
  for (var y = 0; y < 256; y++) {
    for (var x = 0; x < 256; x++) {
      image.setPixelRgba(x, y, (x * 255 ~/ 255), (y * 255 ~/ 255), 120, 255);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}


/// New camera icon for a filter, from camera_icons.dart: an original
/// camera drawing for every filter, not a shared Material icon and not
/// a copied asset. The strip cards and the camera button both use it.
Widget _filterIcon(RetroFilter filter, double size) => newCameraIcon(filter, size);

/// Liquid glass, as Darren supplied it: ClipRRect, BackdropFilter blur,
/// semi-transparent white, and a subtle white border to catch the light.
/// Values match his code: blur 20, opacity 0.1, border white 0.2 at 1.5.
/// withValues is used instead of the deprecated withOpacity, same values.
class LiquidGlassContainer extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final double blur;
  final double opacity;
  const LiquidGlassContainer({super.key, required this.child, this.borderRadius = 20.0, this.blur = 20.0, this.opacity = 0.1});
  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            color: Colors.white.withValues(alpha: opacity),
            border: Border.all(color: Colors.white.withValues(alpha: 0.25), width: 1.5),
          ),
          child: Stack(
            children: [
              // Top gloss: a specular highlight that makes the panel read as
              // liquid glass, not just frosted blur. Cheap gradient, no blur.
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(borderRadius),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.center,
                      colors: [Colors.white.withValues(alpha: 0.18), Colors.white.withValues(alpha: 0.0)],
                    ),
                  ),
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

// Thumb processing on an isolate, so the main thread never blocks while
// thumbs are built. That was a major cause of picker first-open and scroll
// lag: 39 filters at 256x256 on the UI thread, during navigation.
Uint8List _thumbIsolateJob(Map<String, Object> job) {
  final bytes = job['bytes'] as Uint8List;
  final index = job['index'] as int;
  return processPhotoBytes(bytes, RetroFilter.values[index]);
}

// Downscale for Darkroom preview, on an isolate, so opening Darkroom
// never blocks the UI thread on a full phone photo decode and resize.
Uint8List _downscaleTo720(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null || decoded.width <= 720) return bytes;
    final resized = img.copyResize(decoded, width: 720);
    return Uint8List.fromList(img.encodeJpg(resized, quality: 70));
  } catch (_) {
    return bytes;
  }
}

Uint8List downscaleIsolateJob(Uint8List bytes) => _downscaleTo720(bytes);

// Darkroom preview and save processing, on an isolate, with exactly the
// same parameters as the old main-thread call. All values in the map
// are sendable (bytes, int, bool, double, String), so compute can carry
// them. This is what keeps slider drags and page transitions fluid:
// per-pixel processing used to run on the UI thread and freeze the app
// for every preview update.
Uint8List darkroomIsolateJob(Map<String, dynamic> job) {
  return processPhotoBytes(
    job['source'] as Uint8List,
    RetroFilter.values[job['filter'] as int],
    dateStamp: job['dateStamp'] as bool,
    dateText: job['dateText'] as String?,
    doubleExposureBytes: job['doubleSource'] as Uint8List?,
    tempAdjust: job['tempAdjust'] as double,
    tintAdjust: job['tintAdjust'] as double,
    exposureAdjust: job['exposureAdjust'] as double,
    saturationAdjust: job['saturationAdjust'] as double,
    lutIntensity: job['lutIntensity'] as double,
    fisheye: job['fisheye'] as bool,
    lightLeak: job['lightLeak'] as bool,
    dust: job['dust'] as bool,
    prism: job['prism'] as bool,
    colorFlash: job['colorFlash'] as bool,
    nd: job['nd'] as bool,
    beauty: job['beauty'] as bool,
    starburst: job['starburst'] as bool,
  );
}

Widget _cameraCard({required RetroFilter filter, required bool selected, required Uint8List? thumb, required VoidCallback onTap, VoidCallback? onLongPress}) {
  return SizedBox(
    width: 76,
    child: GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.all(Radius.circular(24)),
            ),
            clipBehavior: Clip.antiAlias,
            child: RepaintBoundary(child: Stack(
              fit: StackFit.expand,
              children: [
                // Thumb behind glass, at 0.6 so the colourful page
                // behind it also shows through, then the user's
                // LiquidGlassContainer over it, with the before detailed
                // coloured icon centred in it, concentric, for every filter.
                Container(decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF2A2A2A), Color(0xFF000000)], begin: Alignment.topLeft, end: Alignment.bottomRight))),
                if (thumb != null) Positioned.fill(child: Opacity(opacity: 0.6, child: Image.memory(thumb, fit: BoxFit.cover))),
                Positioned.fill(child: LiquidGlassContainer(borderRadius: 24, blur: 12, opacity: 0.1, child: Center(child: _filterIcon(filter, 36)))),
              ],
            )),
          ),
        const SizedBox(height: 6),
        SizedBox(
          width: 76,
          child: Text(filter.label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, height: 1.4, fontWeight: selected ? FontWeight.bold : FontWeight.w500, color: selected ? Color(0xFFF2F2F7) : Colors.white70)),
        ),
        ],
      ),
    ),
  );
}

class PickerPage extends StatefulWidget {
  const PickerPage({super.key});
  @override
  State<PickerPage> createState() => _PickerPageState();
}

class _PickerPageState extends State<PickerPage> {
  final Set<RetroFilter> _hidden = {};
  final Map<RetroFilter, Uint8List> _thumbs = {};

  @override
  void initState() {
    super.initState();
    _loadThumbs();
  }

  // Thumbs load one filter at a time, on an isolate, after the first frame,
  // so opening the picker and scrolling never block the UI thread.
  // Glass cards show their dark base until a thumb is ready.
  // Rebuilds are batched: the old code called setState for every one
  // of the 39 thumbs, rebuilding every glass card and its BackdropFilter
  // 39 times while the user was trying to scroll. Now a rebuild happens
  // every 8 thumbs, and on the last one, so thumbs still appear
  // progressively without the rebuild storm.
  Future<void> _loadThumbs() async {
    final sample = _samplePhotoBytes();
    var done = 0;
    for (final f in RetroFilter.values) {
      try {
        final thumb = await compute(_thumbIsolateJob, {'bytes': sample, 'index': f.index});
        if (!mounted) return;
        _thumbs[f] = thumb;
        done++;
        if (done % 8 == 0 || done == RetroFilter.values.length) setState(() {});
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Camellia', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22, height: 1.2, letterSpacing: 0.5)),
        backgroundColor: Colors.black,
        actions: [
          if (_hidden.isNotEmpty)
            TextButton(
              onPressed: () => setState(_hidden.clear),
              child: const Text('Show all'),
            ),
          IconButton(
            tooltip: 'Collage',
            icon: const Icon(Icons.grid_view),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const CollagePage()),
            ),
          ),
          IconButton(
            tooltip: 'What is new',
            icon: const Icon(Icons.info_outline),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const WhatsNewPage()),
            ),
          ),
          IconButton(
            tooltip: 'Album',
            icon: const Icon(Icons.photo_library),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AlbumPage()),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(child: Container(color: Colors.black)),
          Positioned(top: -80, right: -80, child: Container(width: 320, height: 320, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0xFF0A3A5A), Color(0x000A3A5A)])))),
          Positioned(top: 200, left: -100, child: Container(width: 280, height: 280, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0x55FFD54A), Color(0x00FFD54A)])))),
          Positioned(bottom: -60, left: 80, child: Container(width: 260, height: 260, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0x3300BCD4), Color(0x0000BCD4)])))),
          ListView(
                  physics: const BouncingScrollPhysics(),
                  // Pre-build cards beyond the viewport, so fast scrolling
                  // between categories does not rebuild glass cards and
                  // their blurs on every frame. No visual change.
                  scrollCacheExtent: ScrollCacheExtent.pixels(800),
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(
              child: Text(
                'Tap a camera to use it in the viewfinder. The viewfinder stays large for every camera. Long-press a card to hide it from the strip.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 15, height: 1.6),
              ),
            ),
          ),
          for (final category in _categories) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: RepaintBoundary(
                child: LiquidGlassContainer(
                borderRadius: 28,
                blur: 20,
                opacity: 0.12,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Center(child: Text(category, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, height: 1.3, letterSpacing: 0.5))),
                      const SizedBox(height: 16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        runAlignment: WrapAlignment.center,
                        spacing: 12,
                        runSpacing: 16,
                        children: RetroFilter.values.where((f) => f.category == category && !_hidden.contains(f)).map((filter) {
                          return _cameraCard(
                            filter: filter,
                            selected: false,
                            thumb: _thumbs[filter],
                            onTap: () => Navigator.of(context).pop(filter),
                            onLongPress: () => setState(() => _hidden.add(filter)),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
        ],
          ),
        ],
      ),
    );
  }
}

class ViewfinderPage extends StatefulWidget {
  const ViewfinderPage({super.key, required this.filter, this.testPreview});
  final RetroFilter filter;
  final Widget? testPreview;
  @override
  State<ViewfinderPage> createState() => _ViewfinderPageState();
}

class _ViewfinderPageState extends State<ViewfinderPage> with TickerProviderStateMixin {
  late RetroFilter _filter = widget.filter;
  bool _videoMode = false;
  bool _recording = false;
  DateTime? _recordStart;
  Duration _recordElapsed = Duration.zero;
  Timer? _recordTimer;
  bool _showStrip = false;
  late final AnimationController _menuController;
  late final AnimationController _shutterController;
  final ScrollController _stripController = ScrollController();
  bool _showStylePad = false;
  bool _showMenu = false;
  bool _nightMode = false;
  double _zoomLevel = 1.0;
  double _zoomBase = 1.0;
  bool _showExposure = false;
  int _aspectIndex = 0;
  final List<(double, String)> _aspects = [(0.75, '3:4'), (1.333, '4:3'), (1.0, '1:1'), (0.5625, '9:16')];
  String? _filterNotice;
  int _filterNoticeToken = 0;
  bool _showAspectOverlay = false;
  int _aspectOverlayToken = 0;
  double _padX = 0.5;
  double _padY = 0.5;
  double _lutIntensity = 1.0;
  final Map<RetroFilter, Uint8List> _thumbs = {};
  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _cameraIndex = 0;
  bool _flash = false;
  int _timerSeconds = 0;
  bool _grid = true;
  double _temp = 0;
  double _saturationAdjust = 0;
  final double _tint = 0;
  double _exposure = 0;
  int _countdown = 0;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _menuController = AnimationController(vsync: this, value: 0, duration: const Duration(milliseconds: 500));
    _shutterController = AnimationController(vsync: this, value: 1.0, duration: const Duration(milliseconds: 500));
    _initCamera();
    _loadThumbs();
  }

  // Batched rebuilds, same reason as the picker: 39 per-thumb setStates
  // rebuilt the whole viewfinder, including the live camera preview,
  // while the user was switching sections. Now every 8 thumbs, and last.
  Future<void> _loadThumbs() async {
    final sample = _samplePhotoBytes();
    var done = 0;
    for (final f in RetroFilter.values) {
      try {
        final thumb = await compute(_thumbIsolateJob, {'bytes': sample, 'index': f.index});
        if (!mounted) return;
        _thumbs[f] = thumb;
        done++;
        if (done % 8 == 0 || done == RetroFilter.values.length) setState(() {});
      } catch (_) {}
    }
  }

  Future<void> _initCamera() async {
    try {
      // A fresh install has no Camera permission until it is asked for.
      // Without this, camera initialize fails and the preview stays black.
      try {
        // Never let a permission prompt hang the preview forever: if the
        // plugin does not answer in 5s, fall through to camera initialize,
        // which will report its own error with a Grant button.
        final statuses = await [Permission.camera, Permission.microphone].request().timeout(const Duration(seconds: 5), onTimeout: () => <Permission, PermissionStatus>{});
        if (statuses[Permission.camera] != null && statuses[Permission.camera] != PermissionStatus.granted) {
          if (mounted) {
            setState(() => _error = 'Camera permission denied. Tap Grant permission below, then allow Camera and Microphone.');
          }
          return;
        }
      } catch (_) {
        // If the permission plugin cannot run (e.g. in a test), fall through
        // and let camera initialize report its own error.
      }
      final cameras = await availableCameras();
      if (!mounted) return;
      setState(() {
        _cameras = cameras;
        _error = cameras.isEmpty ? 'No camera found on this device.' : null;
      });
      if (cameras.isNotEmpty) {
        await _startCamera(0);
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Camera unavailable: $e');
    }
  }

  Future<void> _restartCamera() async {
    if (!mounted) return;
    setState(() {
      _controller = null;
      _error = null;
    });
    await _initCamera();
    if (mounted && _controller != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Camera restarted: ${_cameras[_cameraIndex].name}')));
    }
  }

  Future<void> _startCamera(int index) async {
    final old = _controller;
    await old?.dispose();
    // Medium, no audio for preview: high + audio is the most demanding
    // CameraX combination, and on Darren's phone the high preview texture
    // stayed black even though initialize reported success. Video in this
    // build is therefore silent, but visible, which is better than black.
    final controller = CameraController(_cameras[index], ResolutionPreset.medium, enableAudio: false);
    try {
      await controller.initialize();
      await controller.setFlashMode(_flash ? FlashMode.torch : FlashMode.off);
    } catch (e) {
      if (mounted) setState(() => _error = 'Camera failed to start: $e');
      return;
    }
    if (!mounted) return;
    setState(() {
      _controller = controller;
      _cameraIndex = index;
      _zoomLevel = 1.0;
      _zoomBase = 1.0;
    });
  }

  @override
  void dispose() {
    _menuController.dispose();
    _shutterController.dispose();
    _recordTimer?.cancel();
    _controller?.dispose();
    _stripController.dispose();
    super.dispose();
  }

  void _setMenu(bool open) {
    setState(() => _showMenu = open);
    if (MediaQuery.of(context).disableAnimations) {
      _menuController.value = open ? 1 : 0;
    } else {
      animateWithSpring(_menuController, open ? 1 : 0, sheetSpring);
    }
  }

  void _springShutter(double target, SpringDescription spring) {
    if (MediaQuery.of(context).disableAnimations) {
      _shutterController.value = target;
    } else {
      animateWithSpring(_shutterController, target, spring);
    }
  }

  void _selectFilter(RetroFilter f) {
    if (_recording) return;
    final token = ++_filterNoticeToken;
    setState(() {
      _filter = f;
      _filterNotice = f.label;
    });
    Future<void>.delayed(const Duration(milliseconds: 1200), () {
      if (mounted && token == _filterNoticeToken) setState(() => _filterNotice = null);
    });
  }

  void _cycleAspect() {
    final token = ++_aspectOverlayToken;
    setState(() {
      _aspectIndex = (_aspectIndex + 1) % (_aspects.length + 1);
      _showAspectOverlay = true;
    });
    _setMenu(false);
    Future<void>.delayed(const Duration(milliseconds: 1500), () {
      if (mounted && token == _aspectOverlayToken) setState(() => _showAspectOverlay = false);
    });
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _startRecording() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      await controller.startVideoRecording();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Video failed to start: $e')));
      return;
    }
    if (!mounted) return;
    setState(() {
      _recording = true;
      _recordStart = DateTime.now();
      _recordElapsed = Duration.zero;
    });
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _recordStart != null) setState(() => _recordElapsed = DateTime.now().difference(_recordStart!));
    });
  }

  Future<void> _stopRecording() async {
    final controller = _controller;
    if (controller == null) return;
    _recordTimer?.cancel();
    try {
      final file = await controller.stopVideoRecording();
      final dir = await _galleryDir();
      final dest = File('${dir.path}/video_${DateTime.now().millisecondsSinceEpoch}.mp4');
      await File(file.path).copy(dest.path);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Video saved to Album')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Video failed to save: $e')));
    }
    if (mounted) setState(() => _recording = false);
  }

  Future<void> _capture() async {
    if (_videoMode) {
      if (_recording) {
        await _stopRecording();
      } else {
        await _startRecording();
      }
      return;
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _busy) return;
    setState(() => _busy = true);
    try {
      if (_timerSeconds > 0) {
        for (var i = _timerSeconds; i > 0; i--) {
          if (!mounted) return;
          setState(() => _countdown = i);
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        if (mounted) setState(() => _countdown = 0);
      }
      final shot = await controller.takePicture();
      final bytes = await shot.readAsBytes();
      if (!mounted) return;
      final screenAspectCap = MediaQuery.of(context).size.width / MediaQuery.of(context).size.height;
      final captureAspects = [..._aspects, (screenAspectCap, 'FULL')];
      final cropped = cropToAspectBytes(bytes, captureAspects[_aspectIndex].$1);
      await _openDarkroom(cropped);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Capture failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openDarkroom(Uint8List original) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DarkroomPage(
          originalBytes: original,
          filter: _filter,
          tempAdjust: _temp,
          tintAdjust: _tint,
          exposureAdjust: _exposure,
          saturationAdjust: _saturationAdjust,
          lutIntensity: _lutIntensity,
        ),
      ),
    );
  }

  Future<void> _importPhoto() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    await _openDarkroom(bytes);
  }

  Future<void> _openCameraManager() async {
    final chosen = await Navigator.of(context).push<RetroFilter>(
      MaterialPageRoute<RetroFilter>(builder: (_) => const PickerPage()),
    );
    if (chosen != null && mounted) setState(() => _filter = chosen);
  }

  void _updatePad(Offset pos, double w, double h) {
    setState(() {
      _padX = (pos.dx / w).clamp(0.0, 1.0);
      _padY = (pos.dy / h).clamp(0.0, 1.0);
      _temp = _padX * 2 - 1;
      _saturationAdjust = (_padX - 0.5) * 0.4;
      _exposure = (0.5 - _padY) * 2;
    });
  }


  Widget _menuItem(String label, IconData icon, VoidCallback onTap, {bool active = false, double width = 106}) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: 0.30), border: Border.all(color: active ? Colors.amber.shade300 : Colors.white24)),
              child: Center(child: Icon(icon, color: active ? Colors.amber.shade300 : Color(0xFFF2F2F7).withValues(alpha: 0.85), size: 32)),
            ),
            const SizedBox(height: 8),
            Text(label, textAlign: TextAlign.center, style: TextStyle(color: active ? Colors.amber.shade300 : Color(0xFFF2F2F7), fontSize: 14, letterSpacing: 2.0, height: 1.4, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Widget _stylesIcon() {
    return SizedBox(
      width: 32,
      height: 32,
      child: CustomPaint(painter: _DotsPainter()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final controller = _controller;
    final screenAspect = MediaQuery.of(context).size.width / MediaQuery.of(context).size.height;
    final aspectList = [..._aspects, (screenAspect, 'FULL')];
    final aspect = aspectList[_aspectIndex];
    final maxPhotoHeight = MediaQuery.of(context).size.height * 0.62;
    final fullPhotoWidth = MediaQuery.of(context).size.width - 16;
    final photoWidth = fullPhotoWidth < maxPhotoHeight * aspect.$1 ? fullPhotoWidth : maxPhotoHeight * aspect.$1;
    final tone = (_exposure.abs() * 100).round().toString().padLeft(2, '0');
    final color = (_temp.abs() * 100).round().toString().padLeft(2, '0');
    final palette = (_lutIntensity * 100).round().toString();
    final bottomMode = _showStylePad ? 'styles' : (_showExposure ? 'exposure' : 'default');
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: SizedBox(
                    height: 36,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: BackdropFilter(
                              filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.20), border: Border.all(color: Colors.white38), borderRadius: BorderRadius.circular(20)),
                                child: FittedBox(fit: BoxFit.scaleDown, child: Text.rich(TextSpan(children: [TextSpan(text: 'TONE ', style: TextStyle(color: Colors.white70)), TextSpan(text: '$tone  ', style: TextStyle(color: Color(0xFFF2F2F7), fontWeight: FontWeight.bold)), TextSpan(text: 'COLOR ', style: TextStyle(color: Colors.white70)), TextSpan(text: '$color  ', style: TextStyle(color: Color(0xFFF2F2F7), fontWeight: FontWeight.bold)), TextSpan(text: 'PALETTE ', style: TextStyle(color: Colors.white70)), TextSpan(text: palette, style: TextStyle(color: Color(0xFFF2F2F7), fontWeight: FontWeight.bold))], style: TextStyle(fontSize: 13, letterSpacing: 1.0, height: 1.4)))),
                              ),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: IconButton(tooltip: 'Restart camera', icon: Icon(Icons.refresh, color: Color(0xFFF2F2F7).withValues(alpha: 0.85), size: 24), onPressed: _restartCamera),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: IconButton(tooltip: 'Controls', icon: Icon(Icons.grid_on, color: Color(0xFFF2F2F7).withValues(alpha: 0.85), size: 24), onPressed: () => _setMenu(!_showMenu)),
                        ),
                      ],
                    ),
                  ),
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Container(
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: Colors.white24)),
                      child: SizedBox(
                        width: photoWidth,
                        height: photoWidth / aspect.$1,
                      child: GestureDetector(
                        onDoubleTap: () => setState(() => _grid = !_grid),
                        onScaleStart: (_) => _zoomBase = _zoomLevel,
                        onScaleUpdate: (d) async {
                          final controller = _controller;
                          if (controller == null || !controller.value.isInitialized) return;
                          final next = (_zoomBase * d.scale).clamp(1.0, 4.0);
                          try {
                            await controller.setZoomLevel(next);
                          } catch (_) {}
                          if (mounted) setState(() => _zoomLevel = next);
                        },
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                            // BackdropFilter cannot blur a live camera texture on
                            // Android: the camera is a native texture, not
                            // Flutter-drawn content, so raising BackdropFilter
                            // sigma changed nothing on a real phone, even
                            // though golden tests with a gradient preview
                            // showed a blur. Blur the preview itself instead,
                            // with ImageFiltered, which filters the camera
                            // layer. Menu open softens the whole preview
                            // (like an iOS sheet background), aspect window
                            // softens it too, closed preview stays sharp.
                            AnimatedBuilder(
                              animation: _menuController,
                              builder: (context, _) {
                                final blur = _menuController.value * 15 + (_showAspectOverlay ? 12 : 0);
                                Widget preview;
                                if (widget.testPreview != null) {
                                  preview = ColorFiltered(colorFilter: ColorFilter.matrix(livePreviewMatrix(_filter, tempAdjust: _temp, tintAdjust: _tint, exposureAdjust: _exposure, saturationAdjust: _saturationAdjust, lutIntensity: _lutIntensity)), child: FittedBox(fit: BoxFit.cover, child: SizedBox(width: 100, height: 100 / 0.75, child: widget.testPreview!)));
                                } else if (_error != null) {
                                  preview = Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(_error!, textAlign: TextAlign.center),
                                          const SizedBox(height: 16),
                                          ElevatedButton(
                                            onPressed: () {
                                              setState(() => _error = null);
                                              _initCamera();
                                            },
                                            child: const Text('Grant permission'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                } else if (controller != null && controller.value.isInitialized) {
                                  // Live camera is a native texture, not Flutter-drawn content.
                                  // No FittedBox over it: FittedBox scaling a Texture can
                                  // render black on Android with Impeller, which is the
                                  // remaining explanation for v29 staying black after
                                  // ColorFiltered was removed. Cover sizing is done with
                                  // OverflowBox, not Center+SizedBox: Center inside a
                                  // Stack that forces fill can clamp the preview to the
                                  // photo box instead of letting it overflow and be
                                  // cropped, which stretches the sensor image to the
                                  // photo aspect. That was the v30 warp. OverflowBox
                                  // explicitly allows the preview to be larger than the
                                  // photo box, cropped by the photo area ClipRRect,
                                  // so no warp. Filter colour is restored here, without
                                  // FittedBox: if this goes black again on phone, the
                                  // filter matrix itself is the black cause, and v32
                                  // will revert to unfiltered live preview.
                                  final sensorAspect = controller.value.aspectRatio;
                                  final previewAspect = sensorAspect == 0 ? aspect.$1 : 1 / sensorAspect;
                                  final photoHeight = photoWidth / aspect.$1;
                                  final double pw;
                                  final double ph;
                                  if (previewAspect >= aspect.$1) {
                                    ph = photoHeight;
                                    pw = photoHeight * previewAspect;
                                  } else {
                                    pw = photoWidth;
                                    ph = photoWidth / previewAspect;
                                  }
                                  preview = ColorFiltered(colorFilter: ColorFilter.matrix(livePreviewMatrix(_filter, tempAdjust: _temp, tintAdjust: _tint, exposureAdjust: _exposure, saturationAdjust: _saturationAdjust, lutIntensity: _lutIntensity)), child: OverflowBox(maxWidth: pw, maxHeight: ph, alignment: Alignment.center, child: CameraPreview(controller)));
                                } else {
                                  preview = const Center(child: CircularProgressIndicator());
                                }
                                if (blur < 0.1) return preview;
                                // Menu/aspect dim: an opacity overlay over the texture, not a
                                // filter, so the camera cannot go black when the menu opens.
                                return Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    preview,
                                    Container(color: Colors.black.withValues(alpha: (blur / 27 * 0.5).clamp(0.0, 0.5))),
                                  ],
                                );
                              },
                            ),
                            if (_grid) const _GridOverlay(),
                            if (_countdown > 0)
                              Center(child: Text('$_countdown', style: const TextStyle(fontSize: 96, fontWeight: FontWeight.w500))),
                            if (_recording)
                              Positioned(
                                top: 50,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(16)),
                                    child: Text('● REC ${_formatDuration(_recordElapsed)}', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500)),
                                  ),
                                ),
                              ),
                            Positioned(
                              top: 10,
                              left: 0,
                              right: 0,
                              child: Center(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: BackdropFilter(
                                    filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.20), border: Border.all(color: Colors.white38), borderRadius: BorderRadius.circular(16)),
                                      child: Text(_filter.label.toUpperCase(), style: const TextStyle(color: Color(0xFFF2F2F7), fontSize: 13, fontWeight: FontWeight.bold, height: 1.3, letterSpacing: 1.5)),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (_filterNotice != null)
                              Center(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: BackdropFilter(
                                    filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.30), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white38)),
                                      child: Text(_filterNotice!.toUpperCase(), style: const TextStyle(color: Color(0xFFF2F2F7), fontSize: 16, fontWeight: FontWeight.bold, height: 1.3, letterSpacing: 1.5)),
                                    ),
                                  ),
                                ),
                              ),
                            if (_showAspectOverlay)
                              Positioned.fill(
                                child: GestureDetector(
                                  onTap: () => setState(() => _showAspectOverlay = false),
                                  child: BackdropFilter(
                                    filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                                    child: Container(
                                      color: Colors.black.withValues(alpha: 0.25),
                                      child: Center(
                                        child: Container(
                                          padding: const EdgeInsets.all(24),
                                          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.30), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white38)),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Text('ASPECT RATIO', style: TextStyle(color: Colors.white70, fontSize: 11, letterSpacing: 2.0)),
                                              const SizedBox(height: 12),
                                              Text(aspect.$2, style: const TextStyle(color: Color(0xFFF2F2F7), fontSize: 36, fontWeight: FontWeight.bold, height: 1.2)),
                                              const SizedBox(height: 12),
                                              Container(width: aspect.$1 * 80, height: 80, decoration: BoxDecoration(border: Border.all(color: Color(0xFFF2F2F7), width: 2), borderRadius: BorderRadius.circular(8))),
                                              const SizedBox(height: 8),
                                              const Text('Tap to dismiss', style: TextStyle(color: Colors.white70, fontSize: 11)),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (_zoomLevel > 1.01)
                              Positioned(
                                bottom: 10,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: BackdropFilter(
                                      filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white24)),
                                        child: Text('${_zoomLevel.toStringAsFixed(1)}x', style: const TextStyle(color: Color(0xFFF2F2F7), fontSize: 12, fontWeight: FontWeight.w500)),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            Positioned(
                              top: 10,
                              left: 10,
                              child: GestureDetector(
                                onTap: () { if (_recording) return; if (_cameras.length > 1) _startCamera((_cameraIndex + 1) % _cameras.length); },
                                child: Container(width: 36, height: 36, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black54, border: Border.all(color: Colors.white24)), child: Icon(Icons.cameraswitch, color: Color(0xFFF2F2F7).withValues(alpha: 0.85), size: 18)),
                              ),
                            ),
                          ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                ),
                // 300ms, not 400ms, so rapid section taps settle faster
                // and do not stack long panel animations. Slide uses the
                // switch curve directly: the old code applied sheetCurve
                // twice (switchInCurve, then again in CurvedAnimation),
                // which double-springs the slide and reads as jitter.
                AnimatedSwitcher(
                  duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 300),
                  switchInCurve: sheetCurve,
                  switchOutCurve: sheetCurve,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(animation), child: child),
                  ),
                  child: bottomMode == 'styles'
                      ? Column(
                          key: const ValueKey<String>('styles'),
                          children: [
                            const SizedBox(height: 12),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  GestureDetector(
                                    onTap: () => setState(() => _showStylePad = false),
                                    child: Container(width: 40, height: 40, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.transparent, border: Border.all(color: Colors.white24, width: 1.5)), child: Icon(Icons.close, color: Color(0xFFF2F2F7).withValues(alpha: 0.85), size: 20)),
                                  ),
                                GestureDetector(
                                  onPanDown: (d) => _updatePad(d.localPosition, 128, 128),
                                  onPanUpdate: (d) => _updatePad(d.localPosition, 128, 128),
                                  child: Container(
                                    width: 128,
                                    height: 128,
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(colors: [Color(0xFF8A8A92), Color(0xFF2B2B30), Color(0xFF0A0A0A)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: Colors.white24),
                                    ),
                                    child: Stack(
                                      children: [
                                        CustomPaint(size: const Size(128, 128), painter: _DotsPainter(padX: _padX, padY: _padY)),
                                        Positioned(
                                          left: _padX * 128 - 11,
                                          top: _padY * 128 - 11,
                                          child: Container(width: 22, height: 22, decoration: BoxDecoration(shape: BoxShape.circle, color: Color(0xFFF2F2F7), boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)])),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => setState(() {
                                    _padX = 0.5;
                                    _padY = 0.5;
                                    _temp = 0;
                                    _saturationAdjust = 0;
                                    _exposure = 0;
                                    _lutIntensity = 1.0;
                                  }),
                                  child: Container(width: 40, height: 40, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.transparent, border: Border.all(color: Colors.white24, width: 1.5)), child: Icon(Icons.refresh, color: Color(0xFFF2F2F7).withValues(alpha: 0.85), size: 20)),
                                ),
                              ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 114),
                              child: _LutIntensityBar(value: _lutIntensity, onChanged: (v) => setState(() => _lutIntensity = v)),
                            ),
                            const SizedBox(height: 16),
                          ],
                        )
                      : bottomMode == 'exposure'
                          ? Padding(
                              key: const ValueKey<String>('exposure'),
                              padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                              child: Row(
                                children: [
                                  const SizedBox(width: 70, child: Text('EXPOSURE', style: TextStyle(color: Colors.white70, fontSize: 11))),
                                  Expanded(child: Slider(value: _exposure, min: -1, max: 1, divisions: 20, activeColor: Color(0xFFF2F2F7), inactiveColor: Colors.white24, onChanged: (v) => setState(() => _exposure = v))),
                                  SizedBox(width: 40, child: Text(_exposure.toStringAsFixed(1), textAlign: TextAlign.right, style: const TextStyle(color: Colors.white70, fontSize: 12))),
                                ],
                              ),
                            )
                          : Padding(
                              key: const ValueKey<String>('default'),
                              padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  GestureDetector(onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AlbumPage())), onLongPress: _importPhoto, child: SizedBox(width: 64, child: Center(child: Icon(Icons.photo_library, size: 28, color: Color(0xFFF2F2F7).withValues(alpha: 0.85))))),
                                  GestureDetector(
                                    onTap: _capture,
                                    onTapDown: (_) => _springShutter(0.92, buttonSpring),
                                    onTapUp: (_) => _springShutter(1.0, popSpring),
                                    onTapCancel: () => _springShutter(1.0, popSpring),
                                    child: AnimatedBuilder(
                                      animation: _shutterController,
                                      builder: (context, shutterChild) => Transform.scale(scale: _shutterController.value, child: shutterChild),
                                      child: Container(
                                        width: 76,
                                        height: 76,
                                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Color(0xFF8A7A5A), width: 4)),
                                        child: Center(
                                          child: _recording
                                              ? Container(width: 40, height: 40, decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(8)))
                                              : Container(
                                                  width: 62,
                                                  height: 62,
                                                  decoration: BoxDecoration(shape: BoxShape.circle, color: _busy ? Colors.white24 : (_videoMode ? Colors.red : Color(0xFFF2F2F7))),
                                                  child: _busy ? const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator(strokeWidth: 3)) : null,
                                                ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Tooltip(
                                    message: 'Cameras',
                                    child: GestureDetector(
                                      onTap: () => setState(() {
                                        _showStrip = !_showStrip;
                                        if (_showStrip) _showStylePad = false;
                                      }),
                                      onLongPress: _openCameraManager,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          AnimatedSwitcher(
                                            duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 300),
                                            switchInCurve: popCurve,
                                            transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: ScaleTransition(scale: animation, child: child)),
                                            child: SizedBox(key: ValueKey<RetroFilter>(_filter), width: 36, height: 36, child: _filterIcon(_filter, 36)),
                                          ),
                                          SizedBox(
                                            width: 64,
                                            child: Text(_filter.label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 10, height: 1.4, fontWeight: FontWeight.w500)),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                    ],
                                  ),
                                  if (!_showStrip) const SizedBox(height: 10),
                                  if (!_showStrip)
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        TextButton(onPressed: () { if (_recording) return; setState(() {
                                          _videoMode = false;
                                          if (_filter.category == 'Video looks') _filter = RetroFilter.classicSLR;
                                        }); }, child: Text('Photo', style: TextStyle(color: _videoMode ? Colors.white54 : Color(0xFFF2F2F7), fontSize: 16, height: 1.4, fontWeight: _videoMode ? FontWeight.w500 : FontWeight.bold))),
                                        TextButton(onPressed: () { if (_recording) return; setState(() {
                                          _videoMode = true;
                                          if (_filter.category != 'Video looks') _filter = RetroFilter.vhsLook;
                                        }); }, child: Text('Video', style: TextStyle(color: _videoMode ? Color(0xFFF2F2F7) : Colors.white54, fontSize: 16, height: 1.4, fontWeight: _videoMode ? FontWeight.bold : FontWeight.w500))),
                                      ],
                                    ),
                                  if (_videoMode && !_showStrip)
                                    const Padding(
                                      padding: EdgeInsets.only(bottom: 4),
                                      child: Center(child: Text('Video saves unfiltered', style: TextStyle(color: Colors.white54, fontSize: 11))),
                                    ),
                                ],
                              ),
                            ),
                ),
                AnimatedSize(
                  duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 300),
                  curve: sheetCurve,
                  child: _showStrip
                      ? Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  TextButton(onPressed: () { if (_recording) return; setState(() {
                                    _videoMode = false;
                                    if (_filter.category == 'Video looks') _filter = RetroFilter.classicSLR;
                                  }); }, child: Text('Photo', style: TextStyle(color: _videoMode ? Colors.white54 : Color(0xFFF2F2F7), fontSize: 16, height: 1.4, fontWeight: _videoMode ? FontWeight.w500 : FontWeight.bold))),
                                  TextButton(onPressed: () { if (_recording) return; setState(() {
                                    _videoMode = true;
                                    if (_filter.category != 'Video looks') _filter = RetroFilter.vhsLook;
                                  }); }, child: Text('Video', style: TextStyle(color: _videoMode ? Color(0xFFF2F2F7) : Colors.white54, fontSize: 16, height: 1.4, fontWeight: _videoMode ? FontWeight.bold : FontWeight.w500))),
                                ],
                              ),
                            ),
                            SizedBox(
                              height: 104,
                              child: ListView(
                                controller: _stripController,
                                physics: const BouncingScrollPhysics(),
                                scrollCacheExtent: ScrollCacheExtent.pixels(600),
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                children: RetroFilter.values.where((f) => _videoMode ? f.category == 'Video looks' : f.category != 'Video looks').map((f) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4),
                                    child: _cameraCard(filter: f, selected: f == _filter, thumb: _thumbs[f], onTap: () => _selectFilter(f)),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        )
                      : const SizedBox.shrink(),
                ),
                const Spacer(),
                Center(child: Container(width: 120, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 8),
              ],
            ),
            AnimatedBuilder(
              animation: _menuController,
              builder: (context, _) {
                final menuValue = _menuController.value;
                // Closed menu must not stay in the tree: at value 0 it was
                // translated down only 400px with opacity 0, so an invisible
                // menu card still covered the bottom strip area and swallowed
                // strip taps in both Photo and Video modes. Returning an
                // empty widget when closed fixes the picker.
                if (menuValue <= 0.01) return const SizedBox.shrink();
                return Stack(
                  children: [
                    if (menuValue > 0.01)
                      Positioned.fill(
                        child: GestureDetector(onTap: () => _setMenu(false), child: Container(color: Colors.transparent)),
                      ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Transform.translate(
                        offset: Offset(0, (1 - menuValue) * 400),
                        child: Opacity(
                          opacity: menuValue,
                          child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: ClipRRect(
                    borderRadius: BorderRadius.circular(36),
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 45, sigmaY: 45),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [Color(0xFFF2F2F7).withValues(alpha: 0.12), Colors.black.withValues(alpha: 0.15)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                          border: const Border(top: BorderSide(color: Colors.white38)),
                        ),
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white38, borderRadius: BorderRadius.circular(2)))),
                            const SizedBox(height: 80),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _menuItem('FLASH', _flash ? Icons.flash_on : Icons.flash_off, () async {
                                  final next = !_flash;
                                  setState(() => _flash = next);
                                  try {
                                    await controller?.setFlashMode(next ? FlashMode.torch : FlashMode.off);
                                  } catch (e) {
                                    if (context.mounted) {
                                      setState(() => _flash = !next);
                                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Flashlight unavailable: $e')));
                                    }
                                  }
                                }, active: _flash),
                                _menuItem('LIVE', Icons.play_circle_outline, () { if (_recording) return; setState(() {
                                  _videoMode = !_videoMode;
                                  if (_videoMode && _filter.category != 'Video looks') _filter = RetroFilter.vhsLook;
                                  if (!_videoMode && _filter.category == 'Video looks') _filter = RetroFilter.classicSLR;
                                }); }, active: _videoMode),
                                _menuItem('TIMER', Icons.timer, () => setState(() => _timerSeconds = _timerSeconds == 0 ? 3 : 0), active: _timerSeconds > 0),
                              ],
                            ),
                            const SizedBox(height: 48),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _menuItem('EXPOSURE', Icons.exposure, () {
                                  setState(() {
                                    _showExposure = !_showExposure;
                                    if (_showExposure) _showStylePad = false;
                                  });
                                  _setMenu(false);
                                }),
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _showStylePad = !_showStylePad;
                                      if (_showStylePad) _showExposure = false;
                                    });
                                    _setMenu(false);
                                  },
                                  child: SizedBox(
                                    width: 106,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: [
                                        Container(
                                          width: 68,
                                          height: 68,
                                          decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: 0.30), border: Border.all(color: _showStylePad ? Colors.amber.shade300 : Colors.white24)),
                                        child: Center(child: _stylesIcon()),
                                      ),
                                      const SizedBox(height: 6),
                                        Text('STYLES', textAlign: TextAlign.center, style: TextStyle(color: _showStylePad ? Colors.amber.shade300 : Color(0xFFF2F2F7), fontSize: 14, letterSpacing: 2.0, height: 1.4, fontWeight: FontWeight.bold)),
                                      ],
                                    ),
                                  ),
                                ),
                                _menuItem('ASPECT', Icons.aspect_ratio, () => _cycleAspect()),
                              ],
                            ),
                            const SizedBox(height: 48),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _menuItem('NIGHT MODE', Icons.nightlight_round, () => setState(() {
                                  _nightMode = !_nightMode;
                                  _exposure = _nightMode ? 0.3 : 0;
                                }), active: _nightMode, width: 140),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          ],
        );
        },
      ),
          ],
        ),
      ),
    );
  }
}

class _LutIntensityBar extends StatelessWidget {
  const _LutIntensityBar({required this.value, required this.onChanged});
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        return GestureDetector(
          onPanDown: (d) => onChanged((d.localPosition.dx / w).clamp(0.0, 1.0)),
          onPanUpdate: (d) => onChanged((d.localPosition.dx / w).clamp(0.0, 1.0)),
          child: Container(
            height: 28,
            color: Colors.transparent,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 6,
                  height: 16,
                  child: Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), gradient: const LinearGradient(colors: [Color(0xFF7C7C82), Color(0xFFA6A6AB)], begin: Alignment.centerLeft, end: Alignment.centerRight))),
                ),
                Positioned(
                  left: (value * w - 12).clamp(0.0, w - 24),
                  top: 2,
                  child: Container(width: 24, height: 24, decoration: BoxDecoration(shape: BoxShape.circle, color: Color(0xFFF2F2F7), border: Border.all(color: Colors.black26, width: 1), boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)])),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter({this.padX = 0.5, this.padY = 0.5});
  final double padX;
  final double padY;
  @override
  void paint(Canvas canvas, Size size) {
    final hx = (padX * 10).round().clamp(0, 10);
    final hy = (padY * 10).round().clamp(0, 10);
    for (var x = 0; x <= 10; x++) {
      for (var y = 0; y <= 10; y++) {
        final onCross = x == hx || y == hy;
        var alpha = onCross ? 0.95 : 0.45;
        alpha *= 1.0 - (y / 10) * 0.5;
        final paint = Paint()..color = Color(0xFFF2F2F7).withValues(alpha: alpha);
        canvas.drawCircle(Offset((x + 0.5) / 11 * size.width, (y + 0.5) / 11 * size.height), 1.5, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => oldDelegate is _DotsPainter && (oldDelegate.padX != padX || oldDelegate.padY != padY);
}

class _GridOverlay extends StatelessWidget {
  const _GridOverlay();
  @override
  Widget build(BuildContext context) {
    Widget row() => Expanded(
          child: Row(
            children: [Expanded(child: Container()), Container(width: 1, color: Colors.white38), Expanded(child: Container()), Container(width: 1, color: Colors.white38), Expanded(child: Container())],
          ),
        );
    return IgnorePointer(
      child: Column(
        children: [row(), Container(height: 1, color: Colors.white38), row(), Container(height: 1, color: Colors.white38), row()],
      ),
    );
  }
}

class DarkroomPage extends StatefulWidget {
  const DarkroomPage({super.key, required this.originalBytes, required this.filter, this.tempAdjust = 0, this.tintAdjust = 0, this.exposureAdjust = 0, this.saturationAdjust = 0, this.lutIntensity = 1.0});
  final Uint8List originalBytes;
  final RetroFilter filter;
  final double tempAdjust;
  final double tintAdjust;
  final double exposureAdjust;
  final double lutIntensity;
  final double saturationAdjust;
  @override
  State<DarkroomPage> createState() => _DarkroomPageState();
}

class _DarkroomPageState extends State<DarkroomPage> {
  late RetroFilter _filter = widget.filter;
  late double _lutIntensity = widget.lutIntensity;
  late double _tintAdjust = widget.tintAdjust;
  bool _starburst = false;
  Uint8List? _shown;
  // Live preview uses a downscaled copy, so every slider, chip, or switch
  // change processes about 0.5 megapixel (720px wide) instead of a full phone photo.
  // Save always processes the full-resolution original, so saved quality
  // is unchanged.
  Uint8List? _previewBytes;
  Uint8List? _previewDoubleBytes;
  bool _processing = false;
  bool _dirty = false;
  bool _dateStamp = false;
  Uint8List? _doubleBytes;
  bool _lightLeak = false;
  bool _dust = false;
  bool _fisheye = false;
  bool _prism = false;
  bool _colorFlash = false;
  bool _nd = false;
  bool _beauty = false;
  bool _busy = false;

  int _reprocessToken = 0;

  @override
  void initState() {
    super.initState();
    // Show the captured photo immediately, so Darkroom does not open on a
    // blank screen while the downscaled preview is being built.
    _shown = widget.originalBytes;
    _preparePreview();
  }

  void _scheduleReprocess() {
    // Debounce to the latest change only: wait 100ms, and only if no
    // newer change arrived in that window, run one reprocess. The old
    // code called _scheduleReprocess() again here instead of
    // _reprocess(), so it looped forever every 100ms and the preview
    // never updated after any slider, chip, or switch change. That is
    // why Darkroom editing looked broken even though Save, which
    // processes directly, applied the settings.
    final token = ++_reprocessToken;
    Future<void>.delayed(const Duration(milliseconds: 100), () {
      if (mounted && token == _reprocessToken) _reprocess();
    });
  }

  Map<String, dynamic> _darkroomJob(Uint8List source, Uint8List? doubleSource) {
    return {
      'source': source,
      'filter': _filter.index,
      'dateStamp': _dateStamp,
      'dateText': todayStamp(DateTime.now()),
      'doubleSource': doubleSource,
      'tempAdjust': widget.tempAdjust,
      'tintAdjust': _tintAdjust,
      'exposureAdjust': widget.exposureAdjust,
      'saturationAdjust': widget.saturationAdjust,
      'lutIntensity': _lutIntensity,
      'fisheye': _fisheye,
      'lightLeak': _lightLeak,
      'dust': _dust,
      'prism': _prism,
      'colorFlash': _colorFlash,
      'nd': _nd,
      'beauty': _beauty,
      'starburst': _starburst,
    };
  }

  Future<void> _preparePreview() async {
    final preview = await compute(downscaleIsolateJob, widget.originalBytes);
    if (!mounted) return;
    setState(() => _previewBytes = preview);
    await _reprocess();
  }

  Future<void> _reprocess() async {
    // Coalesce rapid slider changes: if a process is already running, run
    // once more afterwards with the latest values instead of stacking
    // several full processes behind each other.
    if (_processing) {
      _dirty = true;
      return;
    }
    _processing = true;
    if (mounted) setState(() => _busy = true);
    try {
      do {
        _dirty = false;
        final source = _previewBytes ?? widget.originalBytes;
        final doubleSource = _previewDoubleBytes ?? _doubleBytes;
        // Isolate, not the UI thread: a 720px per-pixel process used to
        // freeze sliders, toggles, and page transitions while it ran.
        // _dirty coalescing still holds: a change during processing
        // runs once more afterwards, with the latest values only.
        final out = await compute(darkroomIsolateJob, _darkroomJob(source, doubleSource));
        if (mounted) setState(() => _shown = out);
      } while (_dirty && mounted);
    } finally {
      _processing = false;
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDouble() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final preview = await compute(downscaleIsolateJob, bytes);
    if (!mounted) return;
    setState(() {
      _doubleBytes = bytes;
      _previewDoubleBytes = preview;
    });
    await _reprocess();
  }

  Future<void> _save() async {
    // Always save the full-resolution original with the current settings,
    // never the downscaled preview shown on screen.
    if (mounted) setState(() => _busy = true);
    try {
      // Same full-resolution settings as the preview, on an isolate,
      // so Save does not freeze the UI while a full phone photo processes.
      final bytes = await compute(darkroomIsolateJob, _darkroomJob(widget.originalBytes, _doubleBytes));
      final dir = await _galleryDir();
      final name = 'retro_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await File('${dir.path}/$name').writeAsBytes(bytes);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to Album')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _effectSwitch(String label, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(title: Text(label), value: value, dense: true, onChanged: (v) {
      onChanged(v);
      _scheduleReprocess();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Darkroom - ${_filter.label}'),
        backgroundColor: Colors.black,
        actions: [
          IconButton(tooltip: 'Double exposure', icon: const Icon(Icons.layers), onPressed: _pickDouble),
          IconButton(tooltip: 'Save', icon: const Icon(Icons.save), onPressed: _save),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: _shown == null
                  ? const CircularProgressIndicator()
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(_shown!, fit: BoxFit.contain),
                        if (_busy)
                          const Positioned(
                            top: 8,
                            right: 8,
                            child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                          ),
                      ],
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                const SizedBox(width: 40, child: Text('LUT')),
                Expanded(
                  child: _LutIntensityBar(value: _lutIntensity, onChanged: (v) {
                    setState(() => _lutIntensity = v);
                    _scheduleReprocess();
                  }),
                ),
                SizedBox(width: 44, child: Text('${(_lutIntensity * 100).round()}%', textAlign: TextAlign.right)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Row(
              children: [
                const SizedBox(width: 40, child: Text('Tint')),
                Expanded(
                  child: Slider(value: _tintAdjust, min: -1, max: 1, divisions: 20, activeColor: Color(0xFFF2F2F7), inactiveColor: Colors.white24, onChanged: (v) {
                    setState(() => _tintAdjust = v);
                    _scheduleReprocess();
                  }),
                ),
                SizedBox(width: 44, child: Text(_tintAdjust.toStringAsFixed(1), textAlign: TextAlign.right)),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
                  physics: const BouncingScrollPhysics(),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: RetroFilter.values.map((f) {
                final selected = f == _filter;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(f.label),
                    selected: selected,
                    selectedColor: Colors.amber.shade300,
                    labelStyle: TextStyle(color: selected ? Colors.black : Color(0xFFF2F2F7)),
                    onSelected: (_) {
                      setState(() => _filter = f);
                      _scheduleReprocess();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: ListView(
                  physics: const BouncingScrollPhysics(),
              children: [
                _effectSwitch('Date stamp', _dateStamp, (v) => setState(() => _dateStamp = v)),
                _effectSwitch('Light leak', _lightLeak, (v) => setState(() => _lightLeak = v)),
                _effectSwitch('Dust', _dust, (v) => setState(() => _dust = v)),
                _effectSwitch('Fisheye lens', _fisheye, (v) => setState(() => _fisheye = v)),
                _effectSwitch('Prism lens', _prism, (v) => setState(() => _prism = v)),
                _effectSwitch('Colour flash', _colorFlash, (v) => setState(() => _colorFlash = v)),
                _effectSwitch('Starburst', _starburst, (v) => setState(() => _starburst = v)),
                _effectSwitch('ND filter', _nd, (v) => setState(() => _nd = v)),
                _effectSwitch('Beauty smoothing', _beauty, (v) => setState(() => _beauty = v)),
                if (_doubleBytes != null)
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _doubleBytes = null;
                        _previewDoubleBytes = null;
                      });
                      _scheduleReprocess();
                    },
                    child: const Text('Remove double exposure'),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: ElevatedButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Save to Album')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


class WhatsNewPage extends StatelessWidget {
  const WhatsNewPage({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('What is new'), backgroundColor: Colors.black),
      body: ListView(
                  physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: const [
          ListTile(title: Text('v3 - Derived from the full IPA inventory'), subtitle: Text('39 filters, Collage, and this changelog screen. No assets or code were taken from the IPA.')),
          ListTile(title: Text('v2 - Picker, Viewfinder, Darkroom'), subtitle: Text('Camera picker by category, large viewfinder, Darkroom reprocessing, and Album.')),
          ListTile(title: Text('v1 - First original camera'), subtitle: Text('Camera, six original filters, date stamp, double exposure, and gallery.')),
        ],
      ),
    );
  }
}

class CollagePage extends StatefulWidget {
  const CollagePage({super.key});
  @override
  State<CollagePage> createState() => _CollagePageState();
}

class _CollagePageState extends State<CollagePage> {
  final Set<String> _selected = {};
  Uint8List? _result;

  Future<List<File>> _files() async {
    final dir = await _galleryDir();
    final list = dir.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.jpg')).toList();
    list.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    return list;
  }

  Future<void> _create(List<File> files) async {
    final chosen = files.where((f) => _selected.contains(f.path)).toList();
    if (chosen.length < 2) return;
    final bytes = <Uint8List>[];
    for (final f in chosen) {
      bytes.add(await f.readAsBytes());
    }
    final collage = makeCollage(bytes);
    final dir = await _galleryDir();
    await File('${dir.path}/collage_${DateTime.now().millisecondsSinceEpoch}.jpg').writeAsBytes(collage);
    if (mounted) {
      setState(() => _result = collage);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Collage saved to Album')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Collage'), backgroundColor: Colors.black),
      body: FutureBuilder<List<File>>(
        future: _files(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final files = snap.data!;
          if (files.isEmpty) {
            return const Center(child: Text('Save at least 2 photos first, then come back here.', textAlign: TextAlign.center));
          }
          return Column(
            children: [
              if (_result != null)
                SizedBox(height: 180, child: Image.memory(_result!, fit: BoxFit.contain)),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text('Tap photos to select ${_selected.length} so far. Pick 2 or more, then create.'),
              ),
              Expanded(
                child: GridView.builder(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.all(8),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 4, mainAxisSpacing: 4),
                  itemCount: files.length,
                  itemBuilder: (context, i) {
                    final file = files[i];
                    final selected = _selected.contains(file.path);
                    return GestureDetector(
                      onTap: () => setState(() {
                        if (selected) {
                          _selected.remove(file.path);
                        } else {
                          _selected.add(file.path);
                        }
                      }),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.file(file, fit: BoxFit.cover),
                          if (selected) Container(color: Colors.amber.withValues(alpha: 0.4), child: const Icon(Icons.check_circle, color: Color(0xFFF2F2F7))),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: ElevatedButton.icon(
                  onPressed: _selected.length >= 2 ? () => _create(files) : null,
                  icon: const Icon(Icons.grid_view),
                  label: const Text('Create collage'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class AlbumPage extends StatefulWidget {
  const AlbumPage({super.key});
  @override
  State<AlbumPage> createState() => _AlbumPageState();
}

class _AlbumPageState extends State<AlbumPage> {
  Future<List<File>> _files() async {
    final dir = await _galleryDir();
    final list = dir.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.jpg') || f.path.toLowerCase().endsWith('.mp4')).toList();
    list.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Album'), backgroundColor: Colors.black),
      body: FutureBuilder<List<File>>(
        future: _files(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final files = snap.data!;
          if (files.isEmpty) {
            return const Center(child: Text('No saved photos yet.\nTake one from a camera.', textAlign: TextAlign.center));
          }
          return GridView.builder(
                  physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.all(8),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 4, mainAxisSpacing: 4),
            itemCount: files.length,
            itemBuilder: (context, i) {
              final file = files[i];
              final isVideo = file.path.toLowerCase().endsWith('.mp4');
              if (isVideo) {
                return GestureDetector(
                  onTap: () async {
                    final deleted = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(builder: (_) => VideoPlayerPage(file: file)));
                    if (deleted == true && context.mounted) setState(() {});
                  },
                  child: Container(
                    color: Colors.black54,
                    child: const Center(child: Icon(Icons.play_circle_fill, size: 40, color: Colors.white70)),
                  ),
                );
              }
              return GestureDetector(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => Dialog(
                    backgroundColor: Colors.black,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.file(file),
                        TextButton(
                          onPressed: () async {
                            await file.delete();
                            if (context.mounted) {
                              Navigator.of(context).pop();
                            }
                            setState(() {});
                          },
                          child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
                        ),
                      ],
                    ),
                  ),
                ),
                child: Image.file(file, fit: BoxFit.cover),
              );
            },
          );
        },
      ),
    );
  }
}

class VideoPlayerPage extends StatefulWidget {
  const VideoPlayerPage({super.key, required this.file});
  final File file;
  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  late final VideoPlayerController _controller;
  bool _ready = false;
  String? _videoError;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.file(widget.file);
    _controller.initialize().then((_) {
      if (mounted) {
        setState(() => _ready = true);
        _controller.play();
      }
    }).catchError((e) {
      if (mounted) setState(() => _videoError = 'Video failed to play: $e');
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Video'),
        backgroundColor: Colors.black,
        actions: [
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.redAccent),
            onPressed: () async {
              await widget.file.delete();
              if (context.mounted) Navigator.of(context).pop(true);
            },
          ),
        ],
      ),
      backgroundColor: Colors.black,
      body: Center(
        child: _videoError != null
            ? Padding(padding: const EdgeInsets.all(24), child: Text(_videoError!, textAlign: TextAlign.center))
            : _ready
            ? GestureDetector(
                onTap: () {
                  if (_controller.value.isPlaying) {
                    _controller.pause();
                  } else {
                    _controller.play();
                  }
                  setState(() {});
                },
                child: AspectRatio(aspectRatio: _controller.value.aspectRatio, child: VideoPlayer(_controller)),
              )
            : const CircularProgressIndicator(),
      ),
    );
  }
}
