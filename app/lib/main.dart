import 'dart:async';
import 'dart:convert';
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
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:gal/gal.dart';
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

/// Save a copy to the phone's Photos library (MediaStore, album
/// Camellia), so a saved photo or video shows up in the phone gallery
/// immediately instead of living only inside Camellia's private
/// documents folder. Never throws: a gallery failure must not lose
/// the in-app save, which already happened before this is called.
Future<bool> _savePhotoToPhoneGallery(Uint8List bytes, String name) async {
  try {
    await Gal.putImageBytes(bytes, name: name, album: 'Camellia');
    return true;
  } catch (_) {
    return false;
  }
}

Future<bool> _saveVideoToPhoneGallery(String path) async {
  try {
    await Gal.putVideo(path, album: 'Camellia');
    return true;
  } catch (_) {
    return false;
  }
}

/// Apply the recorded filter to a video file with ffmpeg, writing to
/// [outputPath]. Returns true only when ffmpeg succeeded and the
/// output file exists. On any failure the caller keeps the original
/// unfiltered file, so a filter failure never loses a recording.
Future<bool> _applyVideoFilter(
  String inputPath,
  String outputPath,
  RetroFilter filter, {
  double tempAdjust = 0,
  double tintAdjust = 0,
  double exposureAdjust = 0,
  double saturationAdjust = 0,
  double lutIntensity = 1.0,
}) async {
  try {
    final session = await FFmpegKit.executeWithArguments([
      '-y',
      '-i',
      inputPath,
      '-vf',
      ffmpegVideoFilter(filter, tempAdjust: tempAdjust, tintAdjust: tintAdjust, exposureAdjust: exposureAdjust, saturationAdjust: saturationAdjust, lutIntensity: lutIntensity),
      '-c:v',
      'libx264',
      '-preset',
      'veryfast',
      '-crf',
      '23',
      '-pix_fmt',
      'yuv420p',
      '-an',
      outputPath,
    ]);
    final rc = await session.getReturnCode();
    return ReturnCode.isSuccess(rc) && await File(outputPath).exists();
  } catch (_) {
    return false;
  }
}

String _baseName(File file) => file.path.split('/').last;

/// Capture time for sorting: the millis embedded in Camellia's own
/// filenames (for example retro_123456789.jpg), falling back
/// to the file's modified time for anything without that pattern.
int capturedMillis(File file) {
  final match = RegExp(r'_(\d+)\.').firstMatch(_baseName(file));
  final parsed = match == null ? null : int.tryParse(match.group(1)!);
  if (parsed != null) return parsed;
  try {
    return file.statSync().modified.millisecondsSinceEpoch;
  } catch (_) {
    return 0;
  }
}

Future<Set<String>> _loadFavoriteNames() async {
  try {
    final dir = await _galleryDir();
    final file = File('${dir.path}/favorites.json');
    if (!await file.exists()) return {};
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is List) return decoded.whereType<String>().toSet();
  } catch (_) {}
  return {};
}

Future<void> _saveFavoriteNames(Set<String> names) async {
  try {
    final dir = await _galleryDir();
    await File('${dir.path}/favorites.json').writeAsString(jsonEncode(names.toList()));
  } catch (_) {}
}

/// REC timer that updates only itself, once a second. The old code
/// called setState on the whole viewfinder every second while
/// recording, rebuilding the live preview tree, the strip, and the
/// bottom panel for a two-digit clock. That rebuild storm during
/// recording is one of the remaining jitter sources.
class _RecTimer extends StatefulWidget {
  const _RecTimer({required this.start});
  final DateTime start;
  @override
  State<_RecTimer> createState() => _RecTimerState();
}

class _RecTimerState extends State<_RecTimer> {
  Timer? _timer;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed = DateTime.now().difference(widget.start));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _text {
    final m = _elapsed.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = _elapsed.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '● REC $m:$s';
  }

  @override
  Widget build(BuildContext context) => Text(_text, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold));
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
class LiquidGlassContainer extends StatefulWidget {
  final Widget child;
  final double borderRadius;
  final double blur;
  final double opacity;
  // Warp uses a real fragment shader through ImageFilter.shader, so the
  // backdrop behind the panel is actually bent, not just blurred. Small
  // picker cards pass warp: false, because 39 shader filters would cost
  // scroll performance for a bend nobody can see at 64px, and the section
  // panel behind them still warps.
  final bool warp;
  // filter: false skips the BackdropFilter entirely and draws the same
  // dark tint, rim, and gloss as a plain panel. Picker cards use it,
  // because 39 BackdropFilters sampling the backdrop on every scroll
  // frame is what made the filter gallery lag on a 120 Hz screen: the
  // backdrop capture alone costs more than the 8.3 ms frame budget.
  // The section panel behind the cards still uses a real filter, so
  // the page keeps its glass look, just without a filter per card.
  final bool filter;
  const LiquidGlassContainer({super.key, required this.child, this.borderRadius = 20.0, this.blur = 25.0, this.opacity = 0.25, this.warp = true, this.filter = true});
  @override
  State<LiquidGlassContainer> createState() => _LiquidGlassContainerState();
}

class _LiquidGlassContainerState extends State<LiquidGlassContainer> {
  static ui.FragmentProgram? _program;
  static bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    if (widget.warp && _program == null && !_loadFailed) {
      ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag').then((program) {
        if (mounted) {
          setState(() => _program = program);
        } else {
          _program = program;
        }
      }).catchError((_) {
        _loadFailed = true;
      });
    }
  }

  ui.ImageFilter _filter(Size size) {
    // Fallback is the old blur glass: if the shader program never loads,
    // or this backend cannot run ImageFilter.shader (it needs Impeller),
    // the panel still renders, just without the bend.
    final program = _program;
    if (!widget.warp || program == null) {
      return ui.ImageFilter.blur(sigmaX: widget.blur, sigmaY: widget.blur);
    }
    try {
      final shader = program.fragmentShader();
      shader.getUniformFloat('u_radius').set(widget.borderRadius);
      // Bend scales with panel height, capped, so a 36px pill does not
      // bend harder than a wide bar.
      shader.getUniformFloat('u_warp').set((size.height * 0.25).clamp(6.0, 16.0));
      shader.getUniformFloat('u_blur').set(2.0);
      return ui.ImageFilter.shader(shader);
    } catch (_) {
      return ui.ImageFilter.blur(sigmaX: widget.blur, sigmaY: widget.blur);
    }
  }

  // The panel itself: dark tint, rim, gloss, bottom shade, child.
  // Used with a BackdropFilter when filter is true, and on its own
  // when filter is false, so both paths look the same apart from
  // the backdrop sampling.
  Widget _glassPanel() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        // Dock-style liquid glass, from Darren's reference: dark,
        // clear, smoky, not light frosted. A dark tint, so the
        // background shows through but darker, a bright thin rim,
        // a strong top gloss, and a darker bottom edge for lens
        // depth. The warp itself comes from the fragment shader
        // in the BackdropFilter, not from this tint.
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: widget.opacity - 0.05),
            Colors.black.withValues(alpha: widget.opacity + 0.10),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.0),
      ),
      child: Stack(
        children: [
          // Top gloss: a specular highlight along the top edge,
          // the bright rim that makes the panel read as glass.
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.borderRadius),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.center,
                  colors: [Colors.white.withValues(alpha: 0.35), Colors.white.withValues(alpha: 0.0)],
                ),
              ),
            ),
          ),
          // Bottom shade: the darker lower edge of the lens, so
          // the panel has depth instead of a flat tint.
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.borderRadius),
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.center,
                  colors: [Colors.black.withValues(alpha: 0.20), Colors.black.withValues(alpha: 0.0)],
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.filter) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: _glassPanel(),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          return BackdropFilter(
            filter: _filter(size),
            child: _glassPanel(),
          );
        },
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
  // Cards show thumbs at 64px, so filtering a 256px sample wastes
  // about 4x the pixel work per thumb, 39 times, while the user
  // scrolls. Downscale to 128px first: still twice the display
  // size, a quarter of the filter cost.
  final decoded = img.decodeImage(bytes);
  final small = decoded == null
      ? bytes
      : Uint8List.fromList(img.encodeJpg(img.copyResize(decoded, width: 128), quality: 80));
  return processPhotoBytes(small, RetroFilter.values[index]);
}

// Capture processing on an isolate, with the viewfinder filter and
// settings only: no date stamp, no effects. Must be top-level, not a
// closure, because compute only accepts top-level or static functions.
Uint8List _captureIsolateJob(Map<String, Object> job) {
  return processPhotoBytes(
    job['bytes'] as Uint8List,
    RetroFilter.values[job['filter'] as int],
    tempAdjust: job['temp'] as double,
    tintAdjust: job['tint'] as double,
    exposureAdjust: job['exposure'] as double,
    saturationAdjust: job['saturation'] as double,
    lutIntensity: job['lut'] as double,
  );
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
                Positioned.fill(child: LiquidGlassContainer(borderRadius: 24, blur: 20, opacity: 0.25, warp: false, filter: false, child: Center(child: _filterIcon(filter, 36)))),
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
                  // Keep only a small off-screen cache: 800px of glass
                  // panels pre-built ahead of scroll cost frames at
                  // 120 Hz, while 300px still keeps the next section
                  // ready. No visual change.
                  scrollCacheExtent: ScrollCacheExtent.pixels(300),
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
                blur: 25,
                opacity: 0.28,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Center(child: Text(category, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, height: 1.3, letterSpacing: 0.5, color: Color(0xFFF2F2F7)))),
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
  late RetroFilter _recordFilter;
  double _recordTemp = 0;
  double _recordExposure = 0;
  double _recordSaturation = 0;
  double _recordLut = 1.0;
  bool _showStrip = false;
  late final AnimationController _menuController;
  late final AnimationController _shutterController;
  final ScrollController _stripController = ScrollController();
  bool _showStylePad = false;
  bool _showMenu = false;
  bool _nightMode = false;
  double _zoomLevel = 1.0;
  double _zoomBase = 1.0;
  // Zoom range of the active lens, read from the controller after
  // initialize. Defaults to the old 1x to 4x pinch range until the
  // controller reports its own range, so a lens that supports 0.5x
  // or 10x offers those presets instead of clamping them away.
  double _minZoom = 1.0;
  double _maxZoom = 4.0;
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
    _menuController = AnimationController(vsync: this, value: 0, duration: const Duration(milliseconds: 400));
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
    var minZoom = 1.0;
    var maxZoom = 4.0;
    try {
      minZoom = await controller.getMinZoomLevel();
      maxZoom = await controller.getMaxZoomLevel();
    } catch (_) {
      // Some drivers do not report a range; keep the 1x to 4x default.
    }
    if (!mounted) return;
    setState(() {
      _controller = controller;
      _cameraIndex = index;
      _zoomLevel = 1.0;
      _zoomBase = 1.0;
      _minZoom = minZoom;
      _maxZoom = maxZoom > minZoom ? maxZoom : 4.0;
    });
  }

  @override
  void dispose() {
    _menuController.dispose();
    _shutterController.dispose();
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
      _recordFilter = _filter;
      _recordTemp = _temp;
      _recordExposure = _exposure;
      _recordSaturation = _saturationAdjust;
      _recordLut = _lutIntensity;
    });
  }

  Future<void> _stopRecording() async {
    final controller = _controller;
    if (controller == null) return;
    if (mounted) setState(() => _busy = true);
    try {
      final file = await controller.stopVideoRecording();
      final dir = await _galleryDir();
      final dest = File('${dir.path}/video_${DateTime.now().millisecondsSinceEpoch}.mp4');
      await File(file.path).copy(dest.path);
      final filtered = File('${dest.path}.filtered.mp4');
      final ok = await _applyVideoFilter(dest.path, filtered.path, _recordFilter, tempAdjust: _recordTemp, exposureAdjust: _recordExposure, saturationAdjust: _recordSaturation, lutIntensity: _recordLut);
      if (ok) {
        await dest.delete();
        await filtered.rename(dest.path);
      } else if (await filtered.exists()) {
        await filtered.delete();
      }
      final savedToPhotos = await _saveVideoToPhoneGallery(dest.path);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(savedToPhotos ? 'Video saved to Album and Photos' : 'Video saved to Album')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Video failed to save: $e')));
    }
    if (mounted) {
      setState(() {
        _recording = false;
        _busy = false;
      });
    }
  }

  // Label for a camera in the lens picker. The plugin only gives a
  // name, a direction, and an orientation, not a focal length, so
  // lenses are labelled by direction and order: Back 1, Back 2,
  // Front. On a phone like the S23 that exposes several back
  // lenses, each one appears as its own row, and tapping it
  // switches the controller to that physical lens.
  String _lensLabel(int index) {
    final dir = _cameras[index].lensDirection;
    var n = 0;
    for (var i = 0; i <= index; i++) {
      if (_cameras[i].lensDirection == dir) n++;
    }
    final total = _cameras.where((c) => c.lensDirection == dir).length;
    final base = dir == CameraLensDirection.back ? 'Back' : dir == CameraLensDirection.front ? 'Front' : 'Lens';
    return total > 1 ? '$base $n' : base;
  }

  Future<void> _showLensPicker() async {
    if (_cameras.isEmpty) return;
    // Zoom presets, kept to what the active lens actually supports:
    // 0.5x only appears when the lens reports a minimum at or below
    // it, and 10x only when the maximum reaches it.
    const presets = [0.5, 1.0, 2.0, 3.0, 5.0, 10.0];
    final available = presets.where((p) => p >= _minZoom - 0.01 && p <= _maxZoom + 0.01).toList();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Lenses', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFFF2F2F7))),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _cameras.length; i++)
                      ChoiceChip(
                        label: Text(_lensLabel(i)),
                        selected: i == _cameraIndex,
                        selectedColor: Colors.amber.shade300,
                        labelStyle: TextStyle(color: i == _cameraIndex ? Colors.black : const Color(0xFFF2F2F7)),
                        onSelected: (_) {
                          Navigator.of(sheetContext).pop();
                          if (i != _cameraIndex) _startCamera(i);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('Zoom', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFFF2F2F7))),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in available)
                      ChoiceChip(
                        label: Text('${p}x'),
                        selected: (_zoomLevel - p).abs() < 0.05,
                        selectedColor: Colors.amber.shade300,
                        labelStyle: TextStyle(color: (_zoomLevel - p).abs() < 0.05 ? Colors.black : const Color(0xFFF2F2F7)),
                        onSelected: (_) async {
                          Navigator.of(sheetContext).pop();
                          final controller = _controller;
                          if (controller == null) return;
                          try {
                            await controller.setZoomLevel(p);
                          } catch (_) {}
                          if (mounted) setState(() => _zoomLevel = p);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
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
      // Capture saves straight away now: no Darkroom in between.
      // The photo is processed with the current viewfinder filter
      // and settings, saved to the Album and to phone Photos, and
      // the viewfinder stays open. Editing moved to the Album
      // viewer, where the Edit button opens Darkroom for a saved
      // photo instead.
      await _saveCapturedPhoto(cropped);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Capture failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveCapturedPhoto(Uint8List bytes) async {
    try {
      final processed = await compute(
        _captureIsolateJob,
        {'bytes': bytes, 'filter': _filter.index, 'temp': _temp, 'tint': _tint, 'exposure': _exposure, 'saturation': _saturationAdjust, 'lut': _lutIntensity},
      );
      final dir = await _galleryDir();
      final name = 'retro_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await File('${dir.path}/$name').writeAsBytes(processed);
      final savedToPhotos = await _savePhotoToPhoneGallery(processed, name.replaceAll('.jpg', ''));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(savedToPhotos ? 'Saved to Album and Photos' : 'Saved to Album')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
      }
    }
  }

  Future<void> _importPhoto() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    // Import follows the same rule as capture: save straight away
    // with the current filter and settings, and edit it later in
    // the Album viewer if needed.
    await _saveCapturedPhoto(bytes);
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
                          final next = (_zoomBase * d.scale).clamp(_minZoom, _maxZoom);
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
                                    child: _RecTimer(start: _recordStart!),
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
                            if (_zoomLevel > 1.01 || _zoomLevel < 0.99)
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
                                onTap: () { if (_recording) return; _showLensPicker(); },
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
                // 250ms, not 300ms, so rapid section taps settle faster
                // and do not stack long panel animations. Slide uses the
                // switch curve directly: the old code applied sheetCurve
                // twice (switchInCurve, then again in CurvedAnimation),
                // which double-springs the slide and reads as jitter.
                AnimatedSwitcher(
                  duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 250),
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
                                      child: Center(child: Text('Video saves with its filter applied', style: TextStyle(color: Colors.white54, fontSize: 11))),
                                    ),
                                ],
                              ),
                            ),
                ),
                AnimatedSize(
                  duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 250),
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
  const DarkroomPage({super.key, required this.originalBytes, required this.filter, this.tempAdjust = 0, this.tintAdjust = 0, this.exposureAdjust = 0, this.saturationAdjust = 0, this.lutIntensity = 1.0, this.existingPath, this.startOriginal = false});
  final Uint8List originalBytes;
  final RetroFilter filter;
  final double tempAdjust;
  final double tintAdjust;
  final double exposureAdjust;
  final double lutIntensity;
  final double saturationAdjust;
  // Edit mode, from the Album viewer: Save overwrites this file
  // instead of creating a new one, and startOriginal shows the
  // saved photo unchanged until the user changes something. Once
  // they do, the preview applies the chosen filter and settings,
  // so what they see is what Save writes: editing a saved photo
  // re-applies a filter to the already-filtered JPEG, which is
  // why the preview, not the old capture, is the source of truth
  // here.
  final String? existingPath;
  final bool startOriginal;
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
    if (widget.startOriginal) {
      _preparePreviewOnly();
    } else {
      _preparePreview();
    }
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

  // Edit mode only: downscale for later processing, but do not
  // reprocess yet, so the preview stays the saved photo until the
  // user actually changes a filter, slider, or switch.
  Future<void> _preparePreviewOnly() async {
    final preview = await compute(downscaleIsolateJob, widget.originalBytes);
    if (!mounted) return;
    setState(() => _previewBytes = preview);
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
      final existing = widget.existingPath;
      if (existing != null) {
        // Edit mode: overwrite the saved photo in place, then pop
        // back to the viewer, which reloads it. The phone Photos
        // copy is not overwritten (the gallery API only adds new
        // copies), so the viewer offers Save to Photos to export
        // the edited version as a new copy.
        await File(existing).writeAsBytes(bytes);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to Album')));
          Navigator.of(context).pop(true);
        }
        return;
      }
      final dir = await _galleryDir();
      final name = 'retro_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await File('${dir.path}/$name').writeAsBytes(bytes);
      final savedToPhotos = await _savePhotoToPhoneGallery(bytes, name.replaceAll('.jpg', ''));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(savedToPhotos ? 'Saved to Album and Photos' : 'Saved to Album')));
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
                  child: ElevatedButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: Text(widget.existingPath != null ? 'Save changes' : 'Save to Album')),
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
    final collageName = 'collage_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File('${dir.path}/$collageName').writeAsBytes(collage);
    final savedToPhotos = await _savePhotoToPhoneGallery(collage, collageName.replaceAll('.jpg', ''));
    if (mounted) {
      setState(() => _result = collage);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(savedToPhotos ? 'Saved to Album and Photos' : 'Saved to Album')));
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

enum _GalleryFilter { all, photos, videos, favorites, collages }

enum _GallerySort { added, captured }

/// Camellia's own viewer gallery, in the shape of the reference
/// library screen Darren sent: a full-bleed grid with the Library
/// title and item count overlaid on the photos, Filter and Select
/// as pill buttons top right, and a bottom pill bar switching
/// between Library and Collections, plus search by capture date.
/// The filter menu (sort by Date Added / Date Captured, filter by
/// type), Select mode, and a full-screen viewer you can swipe
/// through are kept underneath that look. The reference's iOS-only
/// filters do not apply here, because this gallery holds only
/// Camellia's own saves, not a shared phone library: Shared with
/// You, Captured by Me, and Not in an Album have no meaning for a
/// single app's folder, so the filters are All Items, Photos,
/// Videos, Favorites, and Collages instead. Favorites are kept in
/// favorites.json next to the photos, so they survive restarts.
class AlbumPage extends StatefulWidget {
  const AlbumPage({super.key});
  @override
  State<AlbumPage> createState() => _AlbumPageState();
}

class _AlbumPageState extends State<AlbumPage> {
  _GalleryFilter _filter = _GalleryFilter.all;
  _GallerySort _sort = _GallerySort.added;
  bool _newestFirst = true;
  int _columns = 3;
  bool _selectMode = false;
  final Set<String> _selected = {};
  Set<String> _favorites = {};
  int _tab = 0;
  bool _searchActive = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadFavoriteNames().then((names) {
      if (mounted) setState(() => _favorites = names);
    });
  }

  Future<List<File>> _loadAllFiles() async {
    final dir = await _galleryDir();
    var list = dir.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.jpg') || f.path.toLowerCase().endsWith('.mp4')).toList();
    list.sort((a, b) {
      final av = _sort == _GallerySort.added ? a.statSync().modified.millisecondsSinceEpoch : capturedMillis(a);
      final bv = _sort == _GallerySort.added ? b.statSync().modified.millisecondsSinceEpoch : capturedMillis(b);
      return _newestFirst ? bv.compareTo(av) : av.compareTo(bv);
    });
    return list;
  }

  List<File> _applyFilter(List<File> all) {
    var list = all.where((f) {
      final name = _baseName(f);
      final isVideo = f.path.toLowerCase().endsWith('.mp4');
      switch (_filter) {
        case _GalleryFilter.all:
          return true;
        case _GalleryFilter.photos:
          return !isVideo;
        case _GalleryFilter.videos:
          return isVideo;
        case _GalleryFilter.favorites:
          return _favorites.contains(name);
        case _GalleryFilter.collages:
          return name.startsWith('collage_');
      }
    }).toList();
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((f) {
        final d = DateTime.fromMillisecondsSinceEpoch(capturedMillis(f));
        final date = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
        return date.contains(q) || _baseName(f).toLowerCase().contains(q);
      }).toList();
    }
    return list;
  }

  String _filterLabel() {
    switch (_filter) {
      case _GalleryFilter.all:
        return 'All Items';
      case _GalleryFilter.photos:
        return 'Photos';
      case _GalleryFilter.videos:
        return 'Videos';
      case _GalleryFilter.favorites:
        return 'Favorites';
      case _GalleryFilter.collages:
        return 'Collages';
    }
  }

  Future<void> _openFilterMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.black,
      builder: (context) {
        Widget item(String label, bool active, VoidCallback onTap) {
          return ListTile(
            title: Text(label),
            trailing: active ? const Icon(Icons.check, color: Colors.amber) : null,
            onTap: () {
              Navigator.of(context).pop();
              onTap();
            },
          );
        }

        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const Padding(padding: EdgeInsets.fromLTRB(16, 16, 16, 4), child: Text('Filter', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
              item('Date Added', _sort == _GallerySort.added, () => setState(() => _sort = _GallerySort.added)),
              item('Date Captured', _sort == _GallerySort.captured, () => setState(() => _sort = _GallerySort.captured)),
              const Divider(color: Colors.white24),
              item('All Items', _filter == _GalleryFilter.all, () => setState(() => _filter = _GalleryFilter.all)),
              item('Photos', _filter == _GalleryFilter.photos, () => setState(() => _filter = _GalleryFilter.photos)),
              item('Videos', _filter == _GalleryFilter.videos, () => setState(() => _filter = _GalleryFilter.videos)),
              item('Favorites', _filter == _GalleryFilter.favorites, () => setState(() => _filter = _GalleryFilter.favorites)),
              item('Collages', _filter == _GalleryFilter.collages, () => setState(() => _filter = _GalleryFilter.collages)),
              const Divider(color: Colors.white24),
              const Padding(padding: EdgeInsets.fromLTRB(16, 4, 16, 4), child: Text('View Options', style: TextStyle(color: Colors.white70))),
              item('Grid: 3 across', _columns == 3, () => setState(() => _columns = 3)),
              item('Grid: 4 across', _columns == 4, () => setState(() => _columns = 4)),
              item('Newest first', _newestFirst, () => setState(() => _newestFirst = true)),
              item('Oldest first', !_newestFirst, () => setState(() => _newestFirst = false)),
              const Divider(color: Colors.white24),
              item('Remove Filter', _filter == _GalleryFilter.all && _sort == _GallerySort.added && _newestFirst && _columns == 3, () => setState(() {
                    _filter = _GalleryFilter.all;
                    _sort = _GallerySort.added;
                    _newestFirst = true;
                    _columns = 3;
                  })),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: FutureBuilder<List<File>>(
        future: _loadAllFiles(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final all = snap.data!;
          final files = _tab == 0 ? _applyFilter(all) : all;
          final title = _tab == 1 ? 'Collections' : (_filter == _GalleryFilter.all ? 'Library' : _filterLabel());
          final count = _tab == 1 ? all.length : files.length;
          return Stack(
            children: [
              Positioned.fill(
                child: _tab == 1
                    ? _buildCollections(all)
                    : files.isEmpty
                        ? const Center(child: Text('No saved photos yet.\nTake one from a camera.', textAlign: TextAlign.center))
                        : GridView.builder(
                            physics: const BouncingScrollPhysics(),
                            // First row starts below the header, not
                            // under it: on the phone, a single video
                            // tile sat under the back button and title,
                            // so only its play icon showed, looking
                            // like a stray button instead of a grid
                            // item. Bottom padding keeps the last row
                            // above the bottom bar, like Collections.
                            padding: const EdgeInsets.fromLTRB(0, 160, 0, 120),
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: _columns, crossAxisSpacing: 2, mainAxisSpacing: 2),
                            itemCount: files.length,
                            itemBuilder: (context, i) {
                              final file = files[i];
                              final name = _baseName(file);
                              final isVideo = file.path.toLowerCase().endsWith('.mp4');
                              final selected = _selected.contains(name);
                              final favorite = _favorites.contains(name);
                              return GestureDetector(
                                onTap: () async {
                                  if (_selectMode) {
                                    setState(() {
                                      if (selected) {
                                        _selected.remove(name);
                                      } else {
                                        _selected.add(name);
                                      }
                                    });
                                    return;
                                  }
                                  final changed = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(builder: (_) => GalleryViewerPage(files: files, initialIndex: i)));
                                  if (changed == true && context.mounted) {
                                    final names = await _loadFavoriteNames();
                                    if (context.mounted) setState(() => _favorites = names);
                                  }
                                },
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (isVideo)
                                      Container(
                                        // A video tile must read as a
                                        // tile, not as a black hole:
                                        // dark grey, not black on
                                        // black, with a play icon.
                                        color: const Color(0xFF2C2C2E),
                                        child: const Center(child: Icon(Icons.play_circle_fill, size: 40, color: Colors.white70)),
                                      )
                                    else
                                      Image.file(file, fit: BoxFit.cover),
                                    // Thin cell border, so even a black
                                    // photo or video still shows its
                                    // own grid cell boundary.
                                    Container(decoration: BoxDecoration(border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: 0.5))),
                                    if (favorite) const Positioned(top: 4, right: 4, child: Icon(Icons.star, size: 18, color: Colors.amber)),
                                    if (selected) Container(color: Colors.amber.withValues(alpha: 0.4), child: const Icon(Icons.check_circle, color: Color(0xFFF2F2F7))),
                                  ],
                                ),
                              );
                            },
                          ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Container(
                    height: 190,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x99000000), Color(0x00000000)]),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () => Navigator.of(context).pop(),
                              child: const LiquidGlassContainer(
                                borderRadius: 18,
                                blur: 20,
                                child: SizedBox(width: 36, height: 36, child: Icon(Icons.chevron_left, color: Colors.white)),
                              ),
                            ),
                            const Spacer(),
                            GestureDetector(
                              onTap: _openFilterMenu,
                              child: const LiquidGlassContainer(
                                borderRadius: 18,
                                blur: 20,
                                child: SizedBox(width: 36, height: 36, child: Icon(Icons.filter_list, color: Colors.white, size: 20)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => setState(() {
                                _selectMode = !_selectMode;
                                _selected.clear();
                              }),
                              child: LiquidGlassContainer(
                                borderRadius: 20,
                                blur: 20,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  child: Text(_selectMode ? 'Done' : 'Select', style: const TextStyle(color: Colors.white)),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (_searchActive)
                          LiquidGlassContainer(
                            borderRadius: 20,
                            blur: 20,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              child: Row(
                              children: [
                                const Icon(Icons.search, color: Colors.white70, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _searchController,
                                    autofocus: true,
                                    style: const TextStyle(color: Colors.white),
                                    decoration: const InputDecoration(hintText: 'Search by date, e.g. 2026-10-28', hintStyle: TextStyle(color: Colors.white54), border: InputBorder.none),
                                    onChanged: (v) => setState(() => _searchQuery = v),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => setState(() {
                                    _searchActive = false;
                                    _searchQuery = '';
                                    _searchController.clear();
                                  }),
                                  child: const Icon(Icons.close, color: Colors.white70, size: 20),
                                ),
                              ],
                              ),
                            ),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: Colors.white, shadows: [Shadow(color: Color(0x88000000), blurRadius: 8)])),
                                Text('$count Items', style: const TextStyle(fontSize: 14, color: Colors.white70, shadows: [Shadow(color: Color(0x88000000), blurRadius: 8)])),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_selectMode)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: LiquidGlassContainer(
                        borderRadius: 28,
                        blur: 30,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          child: Row(
                            children: [
                              Expanded(child: Text('${_selected.length} selected', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white))),
                            TextButton(
                              onPressed: _selected.isEmpty
                                  ? null
                                  : () async {
                                      final dir = await _galleryDir();
                                      for (final name in _selected.toList()) {
                                        final file = File('${dir.path}/$name');
                                        if (await file.exists()) await file.delete();
                                      }
                                      final names = _favorites..removeAll(_selected);
                                      await _saveFavoriteNames(names);
                                      if (context.mounted) {
                                        setState(() {
                                          _favorites = names;
                                          _selected.clear();
                                          _selectMode = false;
                                        });
                                      }
                                    },
                              child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
                            ),
                            TextButton(
                              onPressed: _selected.isEmpty
                                  ? null
                                  : () async {
                                      final dir = await _galleryDir();
                                      var saved = 0;
                                      for (final name in _selected) {
                                        final file = File('${dir.path}/$name');
                                        if (!await file.exists()) continue;
                                        final ok = name.toLowerCase().endsWith('.mp4') ? await _saveVideoToPhoneGallery(file.path) : await _savePhotoToPhoneGallery(await file.readAsBytes(), name.replaceAll('.jpg', '').replaceAll('.mp4', ''));
                                        if (ok) saved++;
                                      }
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved $saved of ${_selected.length} to Photos')));
                                        setState(() {
                                          _selected.clear();
                                          _selectMode = false;
                                        });
                                      }
                                    },
                              child: const Text('Save to Photos'),
                            ),
                          ],
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              else
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          LiquidGlassContainer(
                            borderRadius: 32,
                            blur: 30,
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _bottomTab(Icons.photo_library, 'Library', _tab == 0, () => setState(() => _tab = 0)),
                                  _bottomTab(Icons.folder, 'Collections', _tab == 1, () => setState(() => _tab = 1)),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          GestureDetector(
                            onTap: () => setState(() {
                              _tab = 0;
                              _searchActive = true;
                            }),
                            child: const LiquidGlassContainer(
                              borderRadius: 22,
                              blur: 20,
                              child: SizedBox(width: 44, height: 44, child: Icon(Icons.search, color: Colors.white)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _bottomTab(IconData icon, String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(color: active ? Colors.white.withValues(alpha: 0.25) : Colors.transparent, borderRadius: BorderRadius.circular(24)),
        child: Row(
          children: [
            Icon(icon, size: 20, color: active ? const Color(0xFF0A84FF) : Colors.white70),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: active ? const Color(0xFF0A84FF) : Colors.white70)),
          ],
        ),
      ),
    );
  }

  Widget _buildCollections(List<File> all) {
    final groups = <_GalleryFilter, String>{
      _GalleryFilter.all: 'All Items',
      _GalleryFilter.photos: 'Photos',
      _GalleryFilter.videos: 'Videos',
      _GalleryFilter.favorites: 'Favorites',
      _GalleryFilter.collages: 'Collages',
    };
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 190, 16, 120),
      children: groups.entries.map((e) {
        final items = _applyFilterFor(all, e.key);
        final cover = items.isEmpty ? null : items.first;
        final isVideo = cover != null && cover.path.toLowerCase().endsWith('.mp4');
        return GestureDetector(
          onTap: () => setState(() {
            _filter = e.key;
            _tab = 0;
            _searchActive = false;
            _searchQuery = '';
            _searchController.clear();
          }),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: LiquidGlassContainer(
              borderRadius: 16,
              blur: 25,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 64,
                        height: 64,
                        child: cover == null
                            ? Container(color: Colors.white12, child: const Icon(Icons.photo, color: Colors.white54))
                            : isVideo
                                ? Container(color: Colors.black54, child: const Center(child: Icon(Icons.play_circle_fill, color: Colors.white70)))
                                : Image.file(cover, fit: BoxFit.cover),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Color(0xFFF2F2F7))),
                          Text('${items.length} Items', style: const TextStyle(color: Colors.white54)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Colors.white54),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  List<File> _applyFilterFor(List<File> all, _GalleryFilter filter) {
    return all.where((f) {
      final name = _baseName(f);
      final isVideo = f.path.toLowerCase().endsWith('.mp4');
      switch (filter) {
        case _GalleryFilter.all:
          return true;
        case _GalleryFilter.photos:
          return !isVideo;
        case _GalleryFilter.videos:
          return isVideo;
        case _GalleryFilter.favorites:
          return _favorites.contains(name);
        case _GalleryFilter.collages:
          return name.startsWith('collage_');
      }
    }).toList();
  }
}

/// Full-screen viewer for one gallery item, with swipe to the next
/// and previous item in the current filter, pinch zoom on photos,
/// and Favorite / Delete / Save to Photos actions. Photos use
/// InteractiveViewer, videos use a small self-contained player, so
/// a video page does not keep a controller alive for every page.
class GalleryViewerPage extends StatefulWidget {
  const GalleryViewerPage({super.key, required this.files, required this.initialIndex});
  final List<File> files;
  final int initialIndex;
  @override
  State<GalleryViewerPage> createState() => _GalleryViewerPageState();
}

class _GalleryViewerPageState extends State<GalleryViewerPage> {
  late final PageController _pageController;
  late List<File> _files;
  late int _index;
  Set<String> _favorites = {};
  bool _changed = false;
  // Bumped after an Edit save, so the viewer reloads the overwritten
  // file instead of showing the cached image.
  int _editVersion = 0;

  @override
  void initState() {
    super.initState();
    _files = List<File>.from(widget.files);
    _index = widget.initialIndex.clamp(0, _files.length - 1);
    _pageController = PageController(initialPage: _index);
    _loadFavoriteNames().then((names) {
      if (mounted) setState(() => _favorites = names);
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _toggleFavorite() async {
    final name = _baseName(_files[_index]);
    setState(() {
      if (_favorites.contains(name)) {
        _favorites.remove(name);
      } else {
        _favorites.add(name);
      }
      _changed = true;
    });
    await _saveFavoriteNames(_favorites);
  }

  Future<void> _deleteCurrent() async {
    final file = _files[_index];
    await file.delete();
    final names = _favorites..remove(_baseName(file));
    await _saveFavoriteNames(names);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _saveCurrent() async {
    final file = _files[_index];
    final isVideo = file.path.toLowerCase().endsWith('.mp4');
    final ok = isVideo ? await _saveVideoToPhoneGallery(file.path) : await _savePhotoToPhoneGallery(await file.readAsBytes(), _baseName(file).replaceAll('.jpg', ''));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'Saved to Photos' : 'Could not save to Photos')));
    }
  }

  Future<void> _editCurrent() async {
    final file = _files[_index];
    if (file.path.toLowerCase().endsWith('.mp4')) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => DarkroomPage(
          originalBytes: bytes,
          filter: RetroFilter.slide35,
          existingPath: file.path,
          startOriginal: true,
        ),
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _editVersion++;
        _changed = true;
      });
    }
  }

  Future<void> _showMore() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  leading: const Icon(Icons.save_alt, color: Color(0xFFF2F2F7)),
                  title: const Text('Save to Photos', style: TextStyle(color: Color(0xFFF2F2F7))),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _saveCurrent();
                  },
                ),
                ListTile(
                  title: Text(_baseName(_files[_index]), style: const TextStyle(color: Colors.white70)),
                  subtitle: const Text('Camellia Album', style: TextStyle(color: Colors.white54)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_files.isEmpty) {
      return const Scaffold(backgroundColor: Colors.black, body: Center(child: Text('No photos left.')));
    }
    final file = _files[_index];
    final favorite = _favorites.contains(_baseName(file));
    final isVideo = file.path.toLowerCase().endsWith('.mp4');
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('${_index + 1} of ${_files.length}'),
        backgroundColor: Colors.black,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(_changed),
        ),
      ),
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: _files.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (context, i) {
              final item = _files[i];
              final video = item.path.toLowerCase().endsWith('.mp4');
              if (video) return _ViewerVideo(file: item);
              return InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child: Center(child: Image.file(item, key: ValueKey('${item.path}-$_editVersion'), fit: BoxFit.contain)),
              );
            },
          ),
          // Bottom action bar, like the reference gallery viewer:
          // favorite, edit, delete, more, in one dark pill over the
          // photo. Edit opens Darkroom for this saved photo; videos
          // get Save to Photos in its place, since video has no
          // Darkroom. Save to Photos also lives under More.
          Positioned(
            left: 24,
            right: 24,
            bottom: 24,
            child: SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1C1C1E).withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(tooltip: 'Favorite', icon: Icon(favorite ? Icons.favorite : Icons.favorite_border, color: favorite ? Colors.redAccent : const Color(0xFFF2F2F7)), onPressed: _toggleFavorite),
                    if (isVideo)
                      IconButton(tooltip: 'Save to Photos', icon: const Icon(Icons.save_alt, color: Color(0xFFF2F2F7)), onPressed: _saveCurrent)
                    else
                      IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit, color: Color(0xFFF2F2F7)), onPressed: _editCurrent),
                    IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete, color: Color(0xFFF2F2F7)), onPressed: _deleteCurrent),
                    IconButton(tooltip: 'More', icon: const Icon(Icons.more_vert, color: Color(0xFFF2F2F7)), onPressed: _showMore),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ViewerVideo extends StatefulWidget {
  const _ViewerVideo({required this.file});
  final File file;
  @override
  State<_ViewerVideo> createState() => _ViewerVideoState();
}

class _ViewerVideoState extends State<_ViewerVideo> {
  late final VideoPlayerController _controller;
  bool _ready = false;
  String? _error;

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
      if (mounted) setState(() => _error = 'Video failed to play: $e');
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(_error!, textAlign: TextAlign.center)));
    }
    if (!_ready) return const Center(child: CircularProgressIndicator());
    return GestureDetector(
      onTap: () {
        if (_controller.value.isPlaying) {
          _controller.pause();
        } else {
          _controller.play();
        }
        setState(() {});
      },
      child: Center(
        child: Stack(
          alignment: Alignment.center,
          children: [
            AspectRatio(aspectRatio: _controller.value.aspectRatio, child: VideoPlayer(_controller)),
            if (!_controller.value.isPlaying) const Icon(Icons.play_circle_fill, size: 64, color: Colors.white70),
          ],
        ),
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
