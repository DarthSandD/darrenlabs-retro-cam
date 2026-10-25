import 'dart:io';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:image/image.dart' as img;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'filters.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
  runApp(const RetroCamApp());
}

class RetroCamApp extends StatelessWidget {
  const RetroCamApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Retro Cam',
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
  final image = img.Image(width: 48, height: 48, numChannels: 4);
  for (var y = 0; y < 48; y++) {
    for (var x = 0; x < 48; x++) {
      image.setPixelRgba(x, y, (x * 255 ~/ 47), (y * 255 ~/ 47), 120, 255);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 80));
}

LinearGradient _cardGradient(RetroFilter filter) {
  switch (filter.category) {
    case 'Vintage 120':
      return const LinearGradient(colors: [Color(0xFF7FB3D5), Color(0xFF2E4053)], begin: Alignment.topLeft, end: Alignment.bottomRight);
    case 'Inst collection':
      return const LinearGradient(colors: [Color(0xFFF5CBA7), Color(0xFFA569BD)], begin: Alignment.topLeft, end: Alignment.bottomRight);
    case 'Digital':
      return const LinearGradient(colors: [Color(0xFF76D7C4), Color(0xFF1A5276)], begin: Alignment.topLeft, end: Alignment.bottomRight);
    case 'Video looks':
      return const LinearGradient(colors: [Color(0xFFEC7063), Color(0xFF641E16)], begin: Alignment.topLeft, end: Alignment.bottomRight);
    default:
      return const LinearGradient(colors: [Color(0xFFF0B27A), Color(0xFF7E5109)], begin: Alignment.topLeft, end: Alignment.bottomRight);
  }
}

IconData cameraIconForFilter(RetroFilter filter) {
  switch (filter.category) {
    case 'Vintage 135':
      return Icons.photo_camera;
    case 'Vintage 120':
      return Icons.camera_roll;
    case 'Inst collection':
      return Icons.camera_alt;
    case 'Digital':
      return Icons.camera;
    default:
      return Icons.videocam;
  }
}

Widget _cameraCard({required RetroFilter filter, required bool selected, required Uint8List? thumb, required VoidCallback onTap, Widget? trailing}) {
  return GestureDetector(
    onTap: onTap,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            gradient: _cardGradient(filter),
            border: Border.all(color: selected ? Colors.amber.shade300 : Colors.white24, width: selected ? 2 : 1),
            borderRadius: BorderRadius.circular(8),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (thumb != null) Image.memory(thumb, fit: BoxFit.cover) else Container(color: Colors.white12),
              Center(
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.black45),
                  child: Icon(cameraIconForFilter(filter), color: Color(0xFFF2F2F7), size: 22),
                ),
              ),
              if (trailing != null) Positioned(top: 2, right: 2, child: trailing),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: 72,
          child: Text(filter.label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, fontWeight: selected ? FontWeight.bold : FontWeight.normal, color: selected ? Color(0xFFF2F2F7) : Colors.white70)),
        ),
      ],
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
    final sample = _samplePhotoBytes();
    for (final f in RetroFilter.values) {
      try {
        _thumbs[f] = processPhotoBytes(sample, f);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Retro Cam'),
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
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Tap a camera to use it in the viewfinder. The viewfinder stays large for every camera. Tap the eye to hide a camera from the strip.',
              style: TextStyle(color: Colors.white70),
            ),
          ),
          for (final category in _categories) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(category, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 12,
                children: RetroFilter.values.where((f) => f.category == category && !_hidden.contains(f)).map((filter) {
                  return _cameraCard(
                    filter: filter,
                    selected: false,
                    thumb: _thumbs[filter],
                    onTap: () => Navigator.of(context).pop(filter),
                    trailing: GestureDetector(
                      onTap: () => setState(() => _hidden.add(filter)),
                      child: Container(decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.black54), child: const Icon(Icons.visibility_off, size: 14, color: Color(0xFFF2F2F7))),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
          const SizedBox(height: 24),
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

class _ViewfinderPageState extends State<ViewfinderPage> {
  late RetroFilter _filter = widget.filter;
  bool _videoMode = false;
  bool _showStrip = false;
  double _shutterScale = 1.0;
  final ScrollController _stripController = ScrollController();
  bool _showStylePad = false;
  bool _showMenu = false;
  bool _nightMode = false;
  double _zoomLevel = 1.0;
  double _zoomBase = 1.0;
  bool _showExposure = false;
  int _aspectIndex = 0;
  final List<(double, String)> _aspects = [(0.75, '3:4'), (1.333, '4:3'), (1.0, '1:1')];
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
    _initCamera();
    final sample = _samplePhotoBytes();
    for (final f in RetroFilter.values) {
      try {
        _thumbs[f] = processPhotoBytes(sample, f);
      } catch (_) {}
    }
  }

  Future<void> _initCamera() async {
    try {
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

  Future<void> _startCamera(int index) async {
    final old = _controller;
    await old?.dispose();
    final controller = CameraController(_cameras[index], ResolutionPreset.high, enableAudio: false);
    try {
      await controller.initialize();
      await controller.setFlashMode(_flash ? FlashMode.always : FlashMode.off);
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
    _controller?.dispose();
    _stripController.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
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
      await _openDarkroom(bytes);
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

  IconData _cameraIconFor(RetroFilter f) => cameraIconForFilter(f);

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
            Text(label, textAlign: TextAlign.center, style: TextStyle(color: active ? Colors.amber.shade300 : Color(0xFFF2F2F7), fontSize: 14, letterSpacing: 2.0, fontWeight: FontWeight.w400)),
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
    final controller = _controller;
    final aspect = _aspects[_aspectIndex];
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
                              filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.20), border: Border.all(color: Colors.white24), borderRadius: BorderRadius.circular(20)),
                                child: FittedBox(fit: BoxFit.scaleDown, child: Text.rich(TextSpan(children: [TextSpan(text: 'TONE ', style: TextStyle(color: Colors.white70)), TextSpan(text: '$tone  ', style: TextStyle(color: Color(0xFFF2F2F7), fontWeight: FontWeight.w500)), TextSpan(text: 'COLOR ', style: TextStyle(color: Colors.white70)), TextSpan(text: '$color  ', style: TextStyle(color: Color(0xFFF2F2F7), fontWeight: FontWeight.w500)), TextSpan(text: 'PALETTE ', style: TextStyle(color: Colors.white70)), TextSpan(text: palette, style: TextStyle(color: Color(0xFFF2F2F7), fontWeight: FontWeight.w500))], style: TextStyle(fontSize: 13, letterSpacing: 1.0)))),
                              ),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: IconButton(tooltip: 'Controls', icon: Icon(Icons.grid_on, color: Color(0xFFF2F2F7).withValues(alpha: 0.85), size: 24), onPressed: () => setState(() => _showMenu = !_showMenu)),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Container(
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: Colors.white24)),
                    child: AspectRatio(
                      aspectRatio: aspect.$1,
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
                            if (widget.testPreview != null)
                              widget.testPreview!
                            else if (_error != null)
                              Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
                            else if (controller != null && controller.value.isInitialized)
                              CameraPreview(controller)
                            else
                              const Center(child: CircularProgressIndicator()),
                            if (_temp != 0)
                              Container(color: _temp > 0 ? Colors.amber.withValues(alpha: _temp * 0.10) : Colors.blue.withValues(alpha: -_temp * 0.10)),
                            if (_exposure != 0)
                              Container(color: _exposure > 0 ? Color(0xFFF2F2F7).withValues(alpha: _exposure * 0.08) : Colors.black.withValues(alpha: -_exposure * 0.08)),
                            if (_grid) const _GridOverlay(),
                            if (_countdown > 0)
                              Center(child: Text('$_countdown', style: const TextStyle(fontSize: 96, fontWeight: FontWeight.w500))),
                            Positioned(
                              top: 10,
                              left: 0,
                              right: 0,
                              child: Center(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: BackdropFilter(
                                    filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.20), border: Border.all(color: Colors.white24), borderRadius: BorderRadius.circular(16)),
                                      child: Text(_filter.label.toUpperCase(), style: const TextStyle(color: Color(0xFFF2F2F7), fontSize: 13, fontWeight: FontWeight.w400, letterSpacing: 1.5)),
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
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(10)),
                                    child: Text('${_zoomLevel.toStringAsFixed(1)}x', style: const TextStyle(color: Color(0xFFF2F2F7), fontSize: 12, fontWeight: FontWeight.w500)),
                                  ),
                                ),
                              ),
                            Positioned(
                              top: 10,
                              left: 10,
                              child: GestureDetector(
                                onTap: () { if (_cameras.length > 1) _startCamera((_cameraIndex + 1) % _cameras.length); },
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
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 400),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)), child: child),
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
                                    onTapDown: (_) => setState(() => _shutterScale = 0.92),
                                    onTapUp: (_) => setState(() => _shutterScale = 1.0),
                                    onTapCancel: () => setState(() => _shutterScale = 1.0),
                                    child: AnimatedScale(
                                      scale: _shutterScale,
                                      duration: const Duration(milliseconds: 250),
                                      curve: Curves.easeOutBack,
                                      child: Container(
                                        width: 76,
                                        height: 76,
                                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Color(0xFF8A7A5A), width: 4)),
                                        child: Center(
                                          child: Container(
                                            width: 62,
                                            height: 62,
                                            decoration: BoxDecoration(shape: BoxShape.circle, color: _busy ? Colors.white24 : Color(0xFFF2F2F7)),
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
                                            duration: const Duration(milliseconds: 300),
                                            switchInCurve: Curves.easeOutCubic,
                                            transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: ScaleTransition(scale: animation, child: child)),
                                            child: Icon(_cameraIconFor(_filter), key: ValueKey<RetroFilter>(_filter), size: 32, color: Color(0xFFF2F2F7).withValues(alpha: 0.85)),
                                          ),
                                          SizedBox(
                                            width: 64,
                                            child: Text(_filter.label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 10)),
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
                                        TextButton(onPressed: () => setState(() {
                                          _videoMode = false;
                                          if (_filter.category == 'Video looks') _filter = RetroFilter.classicSLR;
                                        }), child: Text('Photo', style: TextStyle(color: _videoMode ? Colors.white54 : Color(0xFFF2F2F7), fontWeight: _videoMode ? FontWeight.normal : FontWeight.bold))),
                                        TextButton(onPressed: () => setState(() {
                                          _videoMode = true;
                                          if (_filter.category != 'Video looks') _filter = RetroFilter.vhsLook;
                                        }), child: Text('Video', style: TextStyle(color: _videoMode ? Color(0xFFF2F2F7) : Colors.white54, fontWeight: _videoMode ? FontWeight.bold : FontWeight.normal))),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeOutCubic,
                  child: _showStrip
                      ? Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  TextButton(onPressed: () => setState(() {
                                    _videoMode = false;
                                    if (_filter.category == 'Video looks') _filter = RetroFilter.classicSLR;
                                  }), child: Text('Photo', style: TextStyle(color: _videoMode ? Colors.white54 : Color(0xFFF2F2F7), fontWeight: _videoMode ? FontWeight.normal : FontWeight.bold))),
                                  TextButton(onPressed: () => setState(() {
                                    _videoMode = true;
                                    if (_filter.category != 'Video looks') _filter = RetroFilter.vhsLook;
                                  }), child: Text('Video', style: TextStyle(color: _videoMode ? Color(0xFFF2F2F7) : Colors.white54, fontWeight: _videoMode ? FontWeight.bold : FontWeight.normal))),
                                ],
                              ),
                            ),
                            SizedBox(
                              height: 96,
                              child: ListView(
                                controller: _stripController,
                                physics: const BouncingScrollPhysics(),
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                children: RetroFilter.values.where((f) => _videoMode ? f.category == 'Video looks' : f.category != 'Video looks').map((f) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4),
                                    child: _cameraCard(filter: f, selected: f == _filter, thumb: _thumbs[f], onTap: () => setState(() => _filter = f)),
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
            if (_showMenu)
              Positioned.fill(
                child: GestureDetector(onTap: () => setState(() => _showMenu = false), child: Container(color: Colors.transparent)),
              ),
            AnimatedSlide(
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              offset: _showMenu ? Offset.zero : const Offset(0, 1),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 400),
                opacity: _showMenu ? 1.0 : 0.0,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: ClipRRect(
                    borderRadius: BorderRadius.circular(36),
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [Color(0xFFF2F2F7).withValues(alpha: 0.06), Colors.black.withValues(alpha: 0.20)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                          border: const Border(top: BorderSide(color: Colors.white24)),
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
                                  setState(() => _flash = !_flash);
                                  await controller?.setFlashMode(_flash ? FlashMode.always : FlashMode.off);
                                }, active: _flash),
                                _menuItem('LIVE', Icons.play_circle_outline, () => setState(() {
                                  _videoMode = !_videoMode;
                                  if (_videoMode && _filter.category != 'Video looks') _filter = RetroFilter.vhsLook;
                                  if (!_videoMode && _filter.category == 'Video looks') _filter = RetroFilter.classicSLR;
                                }), active: _videoMode),
                                _menuItem('TIMER', Icons.timer, () => setState(() => _timerSeconds = _timerSeconds == 0 ? 3 : 0), active: _timerSeconds > 0),
                              ],
                            ),
                            const SizedBox(height: 48),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _menuItem('EXPOSURE', Icons.exposure, () => setState(() {
                                  _showExposure = !_showExposure;
                                  if (_showExposure) _showStylePad = false;
                                  _showMenu = false;
                                })),
                                GestureDetector(
                                  onTap: () => setState(() {
                                    _showStylePad = !_showStylePad;
                                    if (_showStylePad) _showExposure = false;
                                    _showMenu = false;
                                  }),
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
                                        Text('STYLES', textAlign: TextAlign.center, style: TextStyle(color: _showStylePad ? Colors.amber.shade300 : Color(0xFFF2F2F7), fontSize: 14, letterSpacing: 2.0, fontWeight: FontWeight.w400)),
                                      ],
                                    ),
                                  ),
                                ),
                                _menuItem('ASPECT', Icons.aspect_ratio, () => setState(() => _aspectIndex = (_aspectIndex + 1) % _aspects.length)),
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

  @override
  void initState() {
    super.initState();
    _reprocess();
  }

  Future<void> _reprocess() async {
    setState(() => _busy = true);
    final out = await Future<Uint8List>(() => processPhotoBytes(
          widget.originalBytes,
          _filter,
          dateStamp: _dateStamp,
          dateText: todayStamp(DateTime.now()),
          doubleExposureBytes: _doubleBytes,
          tempAdjust: widget.tempAdjust,
          tintAdjust: _tintAdjust,
          exposureAdjust: widget.exposureAdjust,
          saturationAdjust: widget.saturationAdjust,
          lutIntensity: _lutIntensity,
          fisheye: _fisheye,
          lightLeak: _lightLeak,
          dust: _dust,
          prism: _prism,
          colorFlash: _colorFlash,
          nd: _nd,
          beauty: _beauty,
          starburst: _starburst,
        ));
    if (mounted) {
      setState(() {
        _shown = out;
        _busy = false;
      });
    }
  }

  Future<void> _pickDouble() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    _doubleBytes = await picked.readAsBytes();
    await _reprocess();
  }

  Future<void> _save() async {
    final bytes = _shown;
    if (bytes == null) return;
    final dir = await _galleryDir();
    final name = 'retro_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File('${dir.path}/$name').writeAsBytes(bytes);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to Album')));
    }
  }

  Widget _effectSwitch(String label, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(title: Text(label), value: value, dense: true, onChanged: (v) {
      onChanged(v);
      _reprocess();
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
              child: _busy || _shown == null
                  ? const CircularProgressIndicator()
                  : Image.memory(_shown!, fit: BoxFit.contain),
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
                    _reprocess();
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
                    _reprocess();
                  }),
                ),
                SizedBox(width: 44, child: Text(_tintAdjust.toStringAsFixed(1), textAlign: TextAlign.right)),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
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
                      _reprocess();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: ListView(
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
                      setState(() => _doubleBytes = null);
                      _reprocess();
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
    final list = dir.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.jpg')).toList();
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
            padding: const EdgeInsets.all(8),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 4, mainAxisSpacing: 4),
            itemCount: files.length,
            itemBuilder: (context, i) {
              final file = files[i];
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
