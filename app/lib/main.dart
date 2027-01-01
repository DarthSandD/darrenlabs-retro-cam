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

import 'camera_engine.dart';
import 'camera_icons.dart';
import 'filters.dart';
import 'spring.dart';
import 'viewfinder_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // v43 smoothness: cap the image cache so 39 thumbs plus Album
  // grids cannot grow memory until the system starts killing and
  // restarting work, which reads as stutter. 100 MB is plenty for
  // thumbs and viewer previews at phone size.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 100 * 1024 * 1024;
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

/// Bumped whenever a photo or video lands in the Album folder, so an
/// open Album picks up saves that finish in the background.
final ValueNotifier<int> albumRevision = ValueNotifier<int>(0);

/// How often each saved photo was edited. Editing keeps the file name,
/// and Flutter caches images by name, so tiles and the viewer use this
/// in their keys to show the new version.
final Map<String, int> _editVersions = {};

/// Delete a camera or picker file once its photo is saved. Only ever
/// touches the app's own cache folder. Without this every shot left
/// its original behind, three of them with HDR on.
Future<void> _deleteTemp(String path) async {
  try {
    final cache = await getTemporaryDirectory();
    if (path.startsWith('${cache.path}/')) await File(path).delete();
  } catch (_) {}
}

/// Save a copy to the phone's Photos library (MediaStore, album
/// Camellia), so a saved photo or video shows up in the phone gallery
/// immediately instead of living only inside Camellia's private
/// documents folder. Never throws: a gallery failure must not lose
/// the in-app save, which already happened before this is called.
Future<bool> _savePhotoToPhoneGallery(String path) async {
  try {
    await Gal.putImage(path, album: 'Camellia');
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

/// Lens name for a zoom ratio. Top-level and public so unit tests in
/// another library can check the mapping: below 1x is the ultra-wide,
/// 1x is wide, 2-3x is tele, 5x and up is super tele.
String lensNameForZoom(double zoom) {
  if (zoom < 0.99) return 'Ultra-wide';
  if (zoom < 1.5) return 'Wide';
  if (zoom < 4.0) return 'Tele';
  return 'Super tele';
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
  int quarterTurns = 0,
  bool grainEnabled = true,
}) async {
  try {
    final session = await FFmpegKit.executeWithArguments([
      '-y',
      '-i',
      inputPath,
      '-vf',
      ffmpegVideoFilter(filter, tempAdjust: tempAdjust, tintAdjust: tintAdjust, exposureAdjust: exposureAdjust, saturationAdjust: saturationAdjust, lutIntensity: lutIntensity, quarterTurns: quarterTurns, grainEnabled: grainEnabled),
      '-c:v',
      'libx264',
      '-preset',
      'veryfast',
      '-crf',
      '23',
      '-pix_fmt',
      'yuv420p',
      '-an',
      '-movflags',
      '+faststart',
      '-f',
      'mp4',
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

/// Modified time in millis, or 0 if the file vanished or cannot be
/// statted. Used by the Album sort so one bad file cannot fail the
/// whole list.
int modifiedMillis(File file) {
  try {
    return file.statSync().modified.millisecondsSinceEpoch;
  } catch (_) {
    return 0;
  }
}

/// Header dimensions without decoding, for JPEG, PNG, and GIF.
/// Null when the format is unknown or the header is malformed.
(int, int)? _headerDimensions(Uint8List bytes) {
  int be16(int at) => (bytes[at] << 8) | bytes[at + 1];
  int le16(int at) => bytes[at] | (bytes[at + 1] << 8);
  // PNG: signature, then IHDR width/height at offsets 16 and 20.
  if (bytes.length >= 24 &&
      bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47 &&
      bytes[12] == 0x49 && bytes[13] == 0x48 && bytes[14] == 0x44 && bytes[15] == 0x52) {
    final w = (bytes[16] << 24) | (bytes[17] << 16) | (bytes[18] << 8) | bytes[19];
    final h = (bytes[20] << 24) | (bytes[21] << 16) | (bytes[22] << 8) | bytes[23];
    if (w > 0 && h > 0) return (w, h);
    return null;
  }
  // GIF: "GIF87a"/"GIF89a", little-endian width/height at 6 and 8.
  if (bytes.length >= 10 && bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) {
    final w = le16(6);
    final h = le16(8);
    if (w > 0 && h > 0) return (w, h);
    return null;
  }
  // JPEG: walk markers to the SOF segment, which holds height then
  // width. Stops at SOS (scan data follows) or on any malformed
  // segment, so it never reads past the header.
  if (bytes.length >= 4 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
    var i = 2;
    while (i + 9 < bytes.length) {
      if (bytes[i] != 0xFF) return null;
      final marker = bytes[i + 1];
      if (marker == 0xD9 || marker == 0xDA) return null;
      if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
        i += 2;
        continue;
      }
      if (i + 4 > bytes.length) return null;
      final len = be16(i + 2);
      if (len < 2 || i + 2 + len > bytes.length) return null;
      if (marker == 0xC0 || marker == 0xC1 || marker == 0xC2) {
        if (len < 7) return null;
        final h = be16(i + 5);
        final w = be16(i + 7);
        if (w > 0 && h > 0) return (w, h);
        return null;
      }
      i += 2 + len;
    }
  }
  return null;
}

/// Cap an image's longest edge, for untrusted inputs: a photo
/// imported from the phone gallery can be a 200MP S23 Ultra shot,
/// and decoding plus per-pixel processing at that size would
/// allocate hundreds of megabytes per copy and OOM the app. 4000px
/// keeps plenty of quality for a phone photo while bounding memory.
/// Returns the original bytes unchanged when the header proves the
/// image is already small enough. Anything else goes through a
/// sampled dart:ui decode bounded by maxDim, so a crafted file a
/// few kilobytes large with enormous declared dimensions never
/// allocates the full frame: the old version decoded fully first
/// and only then compared sizes, which is exactly the bomb.
/// Throws on undecodable input; every caller catches and shows a
/// message, so a bad file fails gracefully instead of crashing.
Future<Uint8List> capImageBytes(Uint8List bytes, {int maxDim = 4000}) async {
  final dims = _headerDimensions(bytes);
  if (dims != null && dims.$1 <= maxDim && dims.$2 <= maxDim) return bytes;
  // The codec reports the real size before decoding, so the cap also
  // holds for formats whose header we do not parse. Only the longest
  // edge is given a target: passing both stretches the picture.
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(buffer, getTargetSize: (w, h) {
    if (w <= maxDim && h <= maxDim) return const ui.TargetImageSize();
    return w >= h ? ui.TargetImageSize(width: maxDim) : ui.TargetImageSize(height: maxDim);
  });
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  // Always re-encode from here. A small photo in a format the filter
  // pipeline cannot read, such as HEIC from a Samsung gallery, used to
  // be passed through as it was and then failed to import.
  try {
    final width = image.width;
    final height = image.height;
    final rgba = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    if (rgba == null) throw StateError('Could not read image');
    return await compute(_encodeCappedJob, (rgba: rgba, width: width, height: height, maxDim: maxDim));
  } finally {
    image.dispose();
  }
}

Uint8List _encodeCappedJob(({ByteData rgba, int width, int height, int maxDim}) job) {
  final decoded = img.Image.fromBytes(width: job.width, height: job.height, bytes: job.rgba.buffer, numChannels: 4);
  final fitted = decoded.width > job.maxDim || decoded.height > job.maxDim
      ? (decoded.width >= decoded.height
          ? img.copyResize(decoded, width: job.maxDim, interpolation: img.Interpolation.average)
          : img.copyResize(decoded, height: job.maxDim, interpolation: img.Interpolation.average))
      : decoded;
  return Uint8List.fromList(img.encodeJpg(fitted, quality: 95));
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
    await writeFileAtomically(File('${dir.path}/favorites.json'), utf8.encode(jsonEncode(names.toList())));
  } catch (_) {}
}

/// Cameras the user hid with a long press. Kept on disk and shared by
/// the picker and the viewfinder strip. They used to live inside the
/// picker page only, so hiding a camera never reached the strip.
final Set<RetroFilter> _hiddenFilters = {};

Future<void> _loadHiddenFilters() async {
  try {
    final file = File('${(await _galleryDir()).path}/hidden_cameras.json');
    if (!await file.exists()) return;
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is List) _hiddenFilters.addAll(RetroFilter.values.where((f) => decoded.contains(f.name)));
  } catch (_) {}
}

Future<void> _saveHiddenFilters() async {
  try {
    final names = _hiddenFilters.map((f) => f.name).toList();
    await writeFileAtomically(File('${(await _galleryDir()).path}/hidden_cameras.json'), utf8.encode(jsonEncode(names)));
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

// Thumbs for every filter, built once in a single isolate and shared by
// the strip and the picker. Each page used to start 39 isolates of its
// own every time it opened. Colour only, no frame: a white border
// behind the icon made the card look off-balance. 128px is twice the
// display size.
List<Uint8List> _thumbsJob(Uint8List sample) {
  final small = img.copyResize(img.decodeImage(sample)!, width: 128, interpolation: img.Interpolation.average);
  return [for (final f in RetroFilter.values) Uint8List.fromList(img.encodeJpg(applyFilter(small, f, border: false), quality: 80))];
}

Future<List<Uint8List>>? _thumbsFuture;

Future<Map<RetroFilter, Uint8List>> _sharedThumbs() async {
  try {
    final thumbs = await (_thumbsFuture ??= compute(_thumbsJob, _samplePhotoBytes()));
    return {for (final f in RetroFilter.values) f: thumbs[f.index]};
  } catch (_) {
    _thumbsFuture = null;
    return {};
  }
}

// Dart version of the native develop pass, for when the native engine
// is unavailable or out of memory. Works on the base frame only.
// Top-level, because compute only accepts top-level or static functions.
Uint8List captureIsolateJob(({Uint8List bytes, PhotoSettings settings}) job) {
  final s = job.settings;
  return processPhotoBytes(
    job.bytes,
    s.filter,
    tempAdjust: s.temp,
    tintAdjust: s.tint,
    exposureAdjust: s.exposure,
    saturationAdjust: s.saturation,
    lutIntensity: s.lut,
    cropAspect: s.aspect,
    quarterTurns: s.quarterTurns,
    hdrLook: true,
    sharpen: true,
    grainEnabled: s.grain,
  );
}

// Downscale for Darkroom preview, on an isolate, so opening Darkroom
// never blocks the UI thread on a full phone photo decode and resize.
Uint8List _downscaleTo720(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null || decoded.width <= 720) return bytes;
    final resized = img.copyResize(decoded, width: 720, interpolation: img.Interpolation.average);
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
    // Defaults keep older job maps (and tests) working: grain on,
    // full strength, when the caller does not pass these keys.
    grainEnabled: job['grain'] as bool? ?? true,
    grainScale: (job['grainScale'] as num?)?.toDouble() ?? 1.0,
  );
}

Widget _cameraCard({required RetroFilter filter, required bool selected, required Uint8List? thumb, required VoidCallback onTap, VoidCallback? onLongPress, double width = 76}) {
  // Card width is adaptive on the picker page (see PickerPage), so
  // the icon box and icon scale with it instead of staying fixed:
  // 64px box and 36px icon are the proportions at the old 76px card.
  final box = width * 0.84;
  final iconSize = width * 0.47;
  return SizedBox(
    width: width,
    child: GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: box,
            height: box,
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
                // v44 smoothness: decode thumbs at card size, not
                // full size, so strip and picker scrolling does not
                // pay full-resolution image decode per card.
                if (thumb != null) Positioned.fill(child: Opacity(opacity: 0.6, child: Image.memory(thumb, fit: BoxFit.cover, cacheWidth: 256))),
                Positioned.fill(child: LiquidGlassContainer(borderRadius: 24, blur: 20, opacity: 0.25, warp: false, filter: false, child: Center(child: _filterIcon(filter, iconSize)))),
              ],
            )),
          ),
        const SizedBox(height: 6),
        SizedBox(
          width: width,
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
  Map<RetroFilter, Uint8List> _thumbs = {};

  @override
  void initState() {
    super.initState();
    _loadThumbs();
  }

  Future<void> _loadThumbs() async {
    final thumbs = await _sharedThumbs();
    if (mounted) setState(() => _thumbs = thumbs);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Camellia', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22, height: 1.2, letterSpacing: 0.5)),
        backgroundColor: Colors.black,
        actions: [
          if (_hiddenFilters.isNotEmpty)
            TextButton(
              onPressed: () {
                setState(_hiddenFilters.clear);
                _saveHiddenFilters();
              },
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
                      // Adaptive grid: cards fill the row on any phone
                      // width instead of leaving a trailing gap. The
                      // old fixed 76px cards left up to 100px empty on
                      // narrow phones (3 per row in a 334px panel) and
                      // looked cramped on wide ones, which read as
                      // poor responsiveness.
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final inner = constraints.maxWidth;
                          final cols = (inner / 88).floor().clamp(3, 5);
                          final cardWidth = (inner - (cols - 1) * 12) / cols;
                          return Wrap(
                            alignment: WrapAlignment.center,
                            runAlignment: WrapAlignment.center,
                            spacing: 12,
                            runSpacing: 16,
                            children: RetroFilter.values.where((f) => f.category == category && !_hiddenFilters.contains(f)).map((filter) {
                              return _cameraCard(
                                filter: filter,
                                selected: false,
                                thumb: _thumbs[filter],
                                width: cardWidth,
                                onTap: () => Navigator.of(context).pop(filter),
                                onLongPress: () {
                                  setState(() => _hiddenFilters.add(filter));
                                  _saveHiddenFilters();
                                },
                              );
                            }).toList(),
                          );
                        },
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

/// What lies over the bottom of the preview. One at a time.
enum _Panel { none, films, styles, exposure }

class ViewfinderPage extends StatefulWidget {
  const ViewfinderPage({super.key, required this.filter, this.testPreview, this.testTilt});
  final RetroFilter filter;

  /// Stand-ins for the camera and the tilt sensor, in tests.
  final Widget? testPreview;
  final Stream<double?> Function()? testTilt;
  @override
  State<ViewfinderPage> createState() => _ViewfinderPageState();
}

class _ViewfinderPageState extends State<ViewfinderPage> with TickerProviderStateMixin, WidgetsBindingObserver {
  late RetroFilter _filter = widget.filter;
  bool _videoMode = false;
  bool _recording = false;
  DateTime? _recordStart;
  PhotoSettings? _recordSettings;
  _Panel _panel = _Panel.none;
  late final AnimationController _menuController;
  late final AnimationController _shutterController;
  final ScrollController _stripController = ScrollController();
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
  int _aspectIndex = 0;
  final List<(double, String)> _aspects = [(0.75, '3:4'), (1.333, '4:3'), (1.0, '1:1'), (0.5625, '9:16')];
  String? _notice;
  int _noticeToken = 0;
  double _padX = 0.5;
  double _padY = 0.5;
  double _lutIntensity = 1.0;
  Map<RetroFilter, Uint8List> _thumbs = {};
  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _cameraIndex = 0;
  FlashMode _flash = FlashMode.off;

  /// Saved photos of up to 3 instead of up to 12 megapixels.
  bool _small = false;
  int _timerSeconds = 0;
  bool _grid = true;
  bool _level = true;
  bool _grain = true;
  double _temp = 0;
  double _saturationAdjust = 0;
  final double _tint = 0;
  double _exposure = 0;
  int _countdown = 0;
  bool _busy = false;
  String? _error;
  bool _permissionPermanentlyDenied = false;
  // v42 HDR, GCam / Samsung / Apple target: bracketed capture on by
  // default, single-frame HDR look and sharpening always on for
  // capture. Exposure range is read from the controller after
  // start; 0,0 means bracketing is unavailable, fall back to one shot.
  bool _hdrEnabled = true;
  double _minExposureOffset = 0;
  double _maxExposureOffset = 0;
  DateTime _lastZoomAt = DateTime.fromMillisecondsSinceEpoch(0);
  late final LatestOnly<double> _zoom = LatestOnly((z) async => _controller?.setZoomLevel(z));
  // Camera start and stop run one at a time: two overlapping starts
  // left a running camera that nothing pointed at any more.
  final SerialQueue _cameraOps = SerialQueue();
  bool _initializing = false;
  // Photos develop in the background, so the shutter is ready again as
  // soon as the camera is. Videos have their own queue, because one
  // can take minutes. Waiting jobs only hold file paths, not pixels.
  final SerialQueue _photoQueue = SerialQueue();
  final SerialQueue _videoQueue = SerialQueue();
  int _pendingSaves = 0;
  int _countdownToken = 0;

  /// Frames taken and planned while a burst runs, null otherwise.
  (int, int)? _burst;

  /// The newest photo or video, for the Album button.
  File? _latest;
  Timer? _thumbTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _menuController = AnimationController(vsync: this, value: 0, duration: const Duration(milliseconds: 400));
    _shutterController = AnimationController(vsync: this, value: 1.0, duration: const Duration(milliseconds: 500));
    _initCamera();
    albumRevision.addListener(_loadLatest);
    _loadLatest();
    _loadHiddenFilters().then((_) {
      if (mounted) setState(() {});
    });
    _galleryDir().then(recoverStrandedVideos).then((n) {
      if (n > 0) albumRevision.value++;
    }).catchError((_) {});
    // v42 smoothness: thumbs used to start in initState at the same
    // moment as the camera, competing for isolates while the preview
    // was trying to come up. Defer them past the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Which camera is loaded, once. After that only when it changes.
      _showNotice(_filter.label);
      _thumbTimer = Timer(const Duration(milliseconds: 500), _loadThumbs);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // v42 smoothness: 120 Hz was only requested once at startup.
    // Re-apply it when the app comes back, or some phones drop
    // back to 60 Hz after resume and the preview feels laggy.
    if (state == AppLifecycleState.resumed) {
      FlutterDisplayMode.setHighRefreshRate().catchError((_) {});
      _reviveCamera();
    } else if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) {
      // The system takes the camera away in the background. Finish the
      // recording now, while the app can still save it, and do not fire
      // a self-timer into a closed camera.
      _countdownToken++;
      if (_recording) _stopRecording();
    }
  }

  /// Back in the foreground: retry a camera that failed to start once
  /// permission is there, and switch the light back on. Only checks the
  /// permission, never asks: closing the system dialog also counts as
  /// coming back, so asking here would loop.
  Future<void> _reviveCamera() async {
    try {
      if (_controller != null) {
        if (_flash != FlashMode.off) await _applyFlash(_controller!);
      } else if (_error != null && !_initializing && await Permission.camera.isGranted) {
        await _initCamera();
      }
    } catch (_) {}
  }

  /// Off first, then on. The camera plugin remembers that the light was
  /// on even after the camera closed, and then ignores the request to
  /// turn it on, so the light stayed dark after a lens switch.
  Future<void> _applyFlash(CameraController controller) async {
    await controller.setFlashMode(FlashMode.off);
    if (_flash != FlashMode.off) await controller.setFlashMode(_flash);
  }

  Future<void> _loadThumbs() async {
    final thumbs = await _sharedThumbs();
    if (mounted) setState(() => _thumbs = thumbs);
  }

  Future<void> _initCamera() async {
    if (_initializing) return;
    _initializing = true;
    try {
      // A fresh install has no Camera permission until it is asked for.
      // Without this, camera initialize fails and the preview stays black.
      try {
        // No timeout: this waits for a person. The old 5 second limit
        // gave up while the system dialog was still open and showed a
        // camera error on top of a permission that was then granted.
        final statuses = await [Permission.camera, Permission.microphone].request();
        if (statuses[Permission.camera] != null && statuses[Permission.camera] != PermissionStatus.granted) {
          // A permanent denial used to be a dead end: the Grant
          // button just re-requested forever, and the system never
          // shows the prompt again. Route that case to Settings.
          final permanent = statuses[Permission.camera] == PermissionStatus.permanentlyDenied;
          if (mounted) {
            setState(() {
              _permissionPermanentlyDenied = permanent;
              _error = permanent
                  ? 'Camera permission is blocked. Open Settings and allow Camera and Microphone, then come back.'
                  : 'Camera permission denied. Tap Grant permission below, then allow Camera and Microphone.';
            });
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
        _permissionPermanentlyDenied = false;
      });
      if (cameras.isNotEmpty) {
        final back = cameras.indexWhere((c) => c.lensDirection == CameraLensDirection.back);
        await _startCamera(back < 0 ? 0 : back);
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Camera unavailable: $e');
    } finally {
      _initializing = false;
    }
  }

  Future<void> _restartCamera() async {
    // A restart closes the camera, which would end a recording or a
    // shot in progress without saving it.
    if (!mounted || _busy || _recording || _initializing) return;
    setState(() => _error = null);
    if (_cameras.isEmpty) {
      await _initCamera();
    } else {
      await _startCamera(_cameraIndex);
    }
    if (mounted && _controller != null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Camera restarted')));
    }
  }

  Future<void> _startCamera(int index) => _cameraOps.add(() => _startCameraNow(index));

  Future<void> _startCameraNow(int index) async {
    if (!mounted) return;
    // Take the old controller off the screen before closing it: a
    // rebuild in between would draw a closed camera and throw.
    final old = _controller;
    if (old != null) setState(() => _controller = null);
    await old?.dispose();
    // Clarity ladder, v42, correcting v41: the plugin docs say
    // veryHigh is about 1080p, ultraHigh is about 2160p, and max
    // is the highest available. v41 stopped at veryHigh, so it
    // never reached 2160p, which is a large part of why Darren
    // still saw it as not HD next to stock. Try max first, then
    // ultraHigh, veryHigh, high, medium. A max frame can be
    // 50MP+, so processPhotoBytes caps the longest edge to
    // 4000px in memory before the colour pass. Audio stays off:
    // in v30 the high preset plus audio left the preview black
    // even though initialize reported success, and a successful
    // initialize still cannot prove the preview is visible, so a
    // black preview on the phone is still the signal to report.
    CameraController? controller;
    Object? lastError;
    for (final preset in const [ResolutionPreset.max, ResolutionPreset.ultraHigh, ResolutionPreset.veryHigh, ResolutionPreset.high, ResolutionPreset.medium]) {
      final attempt = CameraController(_cameras[index], preset, enableAudio: false);
      try {
        await attempt.initialize();
        controller = attempt;
        break;
      } catch (e) {
        lastError = e;
        try {
          await attempt.dispose();
        } catch (_) {}
      }
    }
    if (controller == null) {
      if (mounted) {
        setState(() {
          _controller = null;
          _error = 'Camera failed to start: $lastError';
        });
      }
      return;
    }
    // Outside the loop above: a front camera without a light must not
    // look like a camera that cannot start.
    try {
      await _applyFlash(controller);
    } catch (_) {}
    var minZoom = 1.0;
    var maxZoom = 4.0;
    try {
      minZoom = await controller.getMinZoomLevel();
      maxZoom = await controller.getMaxZoomLevel();
    } catch (_) {
      // Some drivers do not report a range; keep the 1x to 4x default.
    }
    var minEv = 0.0;
    var maxEv = 0.0;
    try {
      minEv = await controller.getMinExposureOffset();
      maxEv = await controller.getMaxExposureOffset();
    } catch (_) {
      // No exposure range: bracketing stays off, single shot only.
    }
    if (!mounted) {
      // The page went away while the camera was starting: drop
      // the live controller instead of leaking it. _controller
      // never points at it, so dispose() below cannot reach it.
      await controller.dispose();
      return;
    }
    setState(() {
      _controller = controller;
      _cameraIndex = index;
      _zoomLevel = 1.0;
      _zoomBase = 1.0;
      _minZoom = minZoom;
      _maxZoom = maxZoom >= minZoom ? maxZoom : minZoom;
      _minExposureOffset = minEv;
      _maxExposureOffset = maxEv;
    });
  }

  @override
  void dispose() {
    _thumbTimer?.cancel();
    albumRevision.removeListener(_loadLatest);
    WidgetsBinding.instance.removeObserver(this);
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

  /// A short word over the preview that goes away by itself.
  void _showNotice(String text) {
    final token = ++_noticeToken;
    setState(() => _notice = text);
    Future<void>.delayed(const Duration(milliseconds: 1200), () {
      if (mounted && token == _noticeToken) setState(() => _notice = null);
    });
  }

  void _selectFilter(RetroFilter f) {
    if (_recording) return;
    setState(() => _filter = f);
    _showNotice(f.label);
  }

  void _cycleAspect() {
    setState(() => _aspectIndex = (_aspectIndex + 1) % (_aspects.length + 1));
    _showNotice(_aspectIndex < _aspects.length ? _aspects[_aspectIndex].$2 : 'Full screen');
  }

  void _togglePanel(_Panel panel) {
    if (_recording) return;
    setState(() => _panel = _panel == panel ? _Panel.none : panel);
    if (_showMenu) _setMenu(false);
  }

  ShootMode get _mode => _videoMode ? ShootMode.video : (_nightMode ? ShootMode.night : ShootMode.photo);

  void _setMode(ShootMode mode) {
    if (_recording || _busy || _countdown > 0 || mode == _mode) return;
    final video = mode == ShootMode.video;
    if (!video && _nightMode != (mode == ShootMode.night)) _toggleNight();
    setState(() {
      _videoMode = video;
      if (video && _filter.category != 'Video looks') _filter = RetroFilter.vhsLook;
      if (!video && _filter.category == 'Video looks') _filter = RetroFilter.classicSLR;
    });
    if (video && _flash == FlashMode.auto) _setFlash(FlashMode.off);
  }

  /// Off, automatic, always on. Automatic fires with a single photo in
  /// the dark, so videos and Night Mode only know off and on.
  Future<void> _cycleFlash() => _setFlash(switch (_flash) {
        FlashMode.off when _mode == ShootMode.photo => FlashMode.auto,
        FlashMode.off || FlashMode.auto => FlashMode.torch,
        _ => FlashMode.off,
      });

  Future<void> _setFlash(FlashMode mode) async {
    setState(() => _flash = mode);
    try {
      if (_controller != null) await _applyFlash(_controller!);
    } catch (e) {
      if (mounted) setState(() => _flash = FlashMode.off);
      _showMessage('This camera has no light');
    }
  }

  void _toggleNight() {
    setState(() {
      _nightMode = !_nightMode;
      // Night photos come out a little brighter, unless the exposure was
      // already set by hand.
      if (_nightMode && _exposure == 0) _exposure = _nightExposure;
      if (!_nightMode && _exposure == _nightExposure) _exposure = 0;
    });
    if (_nightMode && _flash == FlashMode.auto) _setFlash(FlashMode.off);
  }

  static const double _nightExposure = 0.3;

  /// Between the back and the front. With several cameras on one side
  /// the first one is used, and the lens sheet has the others.
  Future<void> _flipCamera() async {
    if (_cameras.length < 2 || _busy || _recording || _countdown > 0) return;
    final now = _cameras[_cameraIndex].lensDirection;
    final next = _cameras.indexWhere((c) => c.lensDirection == (now == CameraLensDirection.back ? CameraLensDirection.front : CameraLensDirection.back));
    await _startCamera(next >= 0 ? next : (_cameraIndex + 1) % _cameras.length);
  }

  void _setZoom(double zoom) {
    setState(() => _zoomLevel = zoom);
    _zoom.push(zoom);
  }

  Future<void> _loadLatest() async {
    try {
      final dir = await _galleryDir();
      File? newest;
      var time = -1;
      await for (final f in dir.list()) {
        if (f is! File || !isAlbumFile(f.path)) continue;
        final t = capturedMillis(f);
        if (t > time) {
          time = t;
          newest = f;
        }
      }
      if (mounted) setState(() => _latest = newest);
    } catch (_) {
      // No storage yet: the button keeps its plain icon.
    }
  }

  PhotoSettings _currentSettings({double? aspect, int quarterTurns = 0}) => PhotoSettings(
        filter: _filter,
        temp: _temp,
        tint: _tint,
        exposure: _exposure,
        saturation: _saturationAdjust,
        lut: _lutIntensity,
        aspect: aspect,
        quarterTurns: quarterTurns,
        night: _nightMode,
        grain: _grain,
        small: _small,
      );

  /// Quarter turns to apply to a shot. The front camera looks the other
  /// way, so it turns the other way.
  Future<int> _captureTurns(CameraController controller) async {
    final turns = await nativeDeviceTurns();
    return controller.description.lensDirection == CameraLensDirection.front ? (4 - turns) % 4 : turns;
  }

  void _showMessage(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Count a background save, so the Album button can show it.
  Future<void> _trackSave(Future<void> save) async {
    if (mounted) setState(() => _pendingSaves++);
    try {
      await save;
    } finally {
      if (mounted) setState(() => _pendingSaves--);
    }
  }

  Future<void> _startRecording() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _busy) return;
    setState(() => _busy = true);
    try {
      final settings = _currentSettings(quarterTurns: await _captureTurns(controller));
      await controller.startVideoRecording();
      if (!mounted) return;
      setState(() {
        _recording = true;
        _recordStart = DateTime.now();
        _recordSettings = settings;
      });
    } catch (e) {
      _showMessage('Video failed to start: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // The app went to the background while the recording was starting.
    final state = WidgetsBinding.instance.lifecycleState;
    if (_recording && (state == AppLifecycleState.hidden || state == AppLifecycleState.paused)) {
      await _stopRecording();
    }
  }

  Future<void> _stopRecording() async {
    final controller = _controller;
    final settings = _recordSettings;
    if (controller == null || settings == null || _busy) return;
    setState(() => _busy = true);
    try {
      final file = await controller.stopVideoRecording();
      final dir = await _galleryDir();
      final dest = File('${dir.path}/video_${DateTime.now().millisecondsSinceEpoch}.mp4');
      try {
        await File(file.path).rename(dest.path);
      } on FileSystemException {
        await File(file.path).copy(dest.path);
        await _deleteTemp(file.path);
      }
      albumRevision.value++;
      // The recording is safe in the Album from here. The filter runs
      // behind it, so the camera is free for the next shot.
      unawaited(_trackSave(_videoQueue.add(() => _filterVideo(dest, settings))));
    } catch (e) {
      _showMessage('Video failed to save: $e');
    } finally {
      if (mounted) {
        setState(() {
          _recording = false;
          _busy = false;
        });
      }
    }
  }

  Future<void> _filterVideo(File dest, PhotoSettings s) async {
    _showMessage('Video saved. Adding the filter, keep Camellia open.');
    final filtered = File('${dest.path}.tmp');
    final ok = await _applyVideoFilter(dest.path, filtered.path, s.filter, tempAdjust: s.temp, tintAdjust: s.tint, exposureAdjust: s.exposure, saturationAdjust: s.saturation, lutIntensity: s.lut, quarterTurns: s.quarterTurns, grainEnabled: s.grain) && await atomicReplaceVideo(dest, filtered);
    if (!ok && await filtered.exists()) await filtered.delete();
    if (!await dest.exists()) return;
    albumRevision.value++;
    final savedToPhotos = await _saveVideoToPhoneGallery(dest.path);
    final where = savedToPhotos ? 'Album and Photos' : 'Album';
    _showMessage(ok ? 'Video saved to $where' : 'Filter failed. The original video is in $where');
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

  String _currentLensLabel() => '${_lensLabel(_cameraIndex)} · ${lensNameForZoom(_zoomLevel)} ${_zoomLevel.toStringAsFixed(1)}x';

  Future<void> _showLensPicker() async {
    if (_cameras.isEmpty || _busy || _recording) return;
    final available = zoomPresets(_minZoom, _maxZoom);
    // Many phones expose only one logical back camera to the plugin
    // even when they carry several physical lenses, so the lens
    // choice on those phones IS the zoom: the camera system switches
    // physical lens as zoom crosses its thresholds. The picker
    // therefore always offers named lenses, not just camera rows.
    final backCount = _cameras.where((c) => c.lensDirection == CameraLensDirection.back).length;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Lenses', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFFF2F2F7))),
                const SizedBox(height: 4),
                Text('In use: ${_currentLensLabel()}', style: const TextStyle(fontSize: 13, color: Color(0xFFAEAEB2))),
                const SizedBox(height: 12),
                const Text('Camera', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFFF2F2F7))),
                const SizedBox(height: 8),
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
                const Text('Lens', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFFF2F2F7))),
                const SizedBox(height: 4),
                Text(
                  backCount > 1
                      ? 'Pick a camera above, then its lens.'
                      : 'This phone reports one back camera, so its lenses switch by zoom.',
                  style: const TextStyle(fontSize: 12, color: Color(0xFFAEAEB2)),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in available)
                      ChoiceChip(
                        label: Text('${lensNameForZoom(p)} · ${p.toStringAsFixed(1)}x'),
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
                const SizedBox(height: 12),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: kInk, minimumSize: const Size(0, kTouch), padding: EdgeInsets.zero),
                  icon: const Icon(Icons.restart_alt_rounded, size: 20),
                  label: const Text('Restart camera'),
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _restartCamera();
                  },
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
    if (_countdown > 0) {
      // A second tap during the self-timer cancels it.
      _countdownToken++;
      return;
    }
    if (_controller == null || !_controller!.value.isInitialized || _busy) return;
    // Read MediaQuery before any await, so no BuildContext is used
    // across an async gap.
    final screenAspectCap = MediaQuery.of(context).size.width / MediaQuery.of(context).size.height;
    final aspect = [..._aspects, (screenAspectCap, 'FULL')][_aspectIndex].$1;
    // v42 shutter feedback: press the shutter scale at once, so the
    // tap feels instant.
    _springShutter(0.85, buttonSpring);
    setState(() => _busy = true);
    try {
      if (_timerSeconds > 0 && !await _runCountdown(_timerSeconds)) return;
      final controller = _controller;
      if (!mounted || controller == null) return;
      final settings = _currentSettings(aspect: aspect, quarterTurns: await _captureTurns(controller));
      final frames = await _takeFrames(controller, night: settings.night);
      // The camera is done: hand over to the background and free the
      // shutter. Editing lives in the Album viewer.
      unawaited(_trackSave(_photoQueue.add(() => _savePhoto(frames, settings))));
    } catch (e) {
      _showMessage('Capture failed: $e');
    } finally {
      if (mounted) {
        _springShutter(1.0, buttonSpring);
        setState(() => _busy = false);
      }
    }
  }

  /// False when it was cancelled.
  Future<bool> _runCountdown(int seconds) async {
    final token = ++_countdownToken;
    try {
      for (var i = seconds; i > 0; i--) {
        if (!mounted || token != _countdownToken) return false;
        setState(() => _countdown = i);
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      return mounted && token == _countdownToken;
    } finally {
      if (mounted) setState(() => _countdown = 0);
    }
  }

  /// Camera files for one photo, base frame first. The normal exposure
  /// is taken first, so it matches the moment of the tap, and only its
  /// failure fails the capture. Extra frames are a bonus.
  Future<List<String>> _takeFrames(CameraController controller, {required bool night}) async {
    final frames = [(await controller.takePicture()).path];
    if (!night && !_hdrEnabled) return frames;
    final flashMayFire = _flash == FlashMode.auto;
    var ev = 0.0;
    try {
      final scene = _hdrEnabled || flashMayFire ? await nativeSceneStats(frames.first) : null;
      // A photo with flash cannot be averaged with others: the flash
      // would go off for every one of them.
      if (flashMayFire && (scene?.iso ?? 1000) >= 125) return frames;
      final extra = extraFrames(scene, hdr: _hdrEnabled, night: night, minEv: _minExposureOffset, maxEv: _maxExposureOffset);
      for (final (i, offset) in extra.indexed) {
        if (!mounted) break;
        setState(() => _burst = (i + 1, extra.length + 1));
        if (offset != ev) {
          ev = offset;
          await controller.setExposureOffset(offset);
          // Let the preview settle on the new exposure.
          await Future<void>.delayed(const Duration(milliseconds: 120));
        }
        frames.add((await controller.takePicture()).path);
      }
    } catch (_) {
      // The frames so far still make a photo.
    } finally {
      if (ev != 0) {
        try {
          await controller.setExposureOffset(0);
        } catch (_) {}
      }
      if (mounted) setState(() => _burst = null);
    }
    return frames;
  }

  /// Develop and save one photo. Native engine first, Dart second, so
  /// a native problem can never lose a shot.
  Future<void> _savePhoto(List<String> frames, PhotoSettings settings) async {
    try {
      final dir = await _galleryDir();
      var stamp = DateTime.now().millisecondsSinceEpoch;
      while (await File('${dir.path}/retro_$stamp.jpg').exists()) {
        stamp++;
      }
      final dest = File('${dir.path}/retro_$stamp.jpg');
      final tmp = File('${dest.path}.tmp');
      if (await nativeDevelop(frames, tmp.path, settings)) {
        await tmp.rename(dest.path);
      } else {
        if (await tmp.exists()) await tmp.delete();
        final bytes = await capImageBytes(await File(frames.first).readAsBytes(), maxDim: settings.maxDim);
        await writeFileAtomically(dest, await compute(captureIsolateJob, (bytes: bytes, settings: settings)));
      }
      albumRevision.value++;
      for (final path in frames) {
        await _deleteTemp(path);
      }
      final savedToPhotos = await _savePhotoToPhoneGallery(dest.path);
      _showMessage(savedToPhotos ? 'Saved to Album and Photos' : 'Saved to Album');
    } catch (e) {
      _showMessage('Save failed: $e');
    }
  }

  Future<void> _importPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null || !mounted) return;
      // Same path as a capture, without a crop. Both engines bound the
      // size while decoding, so a 200MP gallery photo is safe.
      final settings = PhotoSettings(filter: _filter, temp: _temp, tint: _tint, exposure: _exposure, saturation: _saturationAdjust, lut: _lutIntensity, grain: _grain, denoise: false, small: _small);
      unawaited(_trackSave(_photoQueue.add(() => _savePhoto([picked.path], settings))));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Import failed: $e')));
      }
    }
  }

  Future<void> _openCameraManager() async {
    if (_recording) return;
    final chosen = await Navigator.of(context).push<RetroFilter>(
      MaterialPageRoute<RetroFilter>(builder: (_) => const PickerPage()),
    );
    // Also rebuilds the strip, in case cameras were hidden or shown.
    if (mounted) setState(() => _filter = chosen ?? _filter);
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


  ColorFilter get _liveColour => ColorFilter.matrix(livePreviewMatrix(_filter, tempAdjust: _temp, tintAdjust: _tint, exposureAdjust: _exposure, saturationAdjust: _saturationAdjust, lutIntensity: _lutIntensity));

  /// The camera picture in a box of the given size, with the colour and
  /// the frame of the chosen camera, or what stands in the way of it.
  Widget _preview(double width, double height) {
    final controller = _controller;
    if (widget.testPreview != null) {
      return ColorFiltered(colorFilter: _liveColour, child: FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: SizedBox(width: 300, height: 400, child: widget.testPreview!)));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined, size: 40, color: Colors.white54),
              const SizedBox(height: 16),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.5)),
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: kActive, foregroundColor: Colors.black, minimumSize: const Size(0, kTouch)),
                onPressed: () async {
                  if (_permissionPermanentlyDenied) {
                    // Returns as soon as Settings opens. _reviveCamera
                    // picks up the new permission when the user is back.
                    await openAppSettings();
                  } else {
                    setState(() => _error = null);
                    _initCamera();
                  }
                },
                child: Text(_permissionPermanentlyDenied ? 'Open Settings' : (_error!.contains('permission') ? 'Grant permission' : 'Restart camera')),
              ),
            ],
          ),
        ),
      );
    }
    if (controller == null || !controller.value.isInitialized) {
      return const Center(child: CircularProgressIndicator(color: kActive, strokeWidth: 3));
    }
    // The live camera is a native texture, not content drawn by Flutter.
    // No FittedBox over it: scaling a Texture that way can render black
    // on Android with Impeller. OverflowBox lets the picture be larger
    // than the box it is cropped to, so it is never stretched.
    final sensorAspect = controller.value.aspectRatio;
    final previewAspect = sensorAspect == 0 ? width / height : 1 / sensorAspect;
    // The same texture can be shown in several tiles at once, which is
    // what makes the multi-lens layouts possible.
    Widget live(double w, double h) {
      final wide = previewAspect >= w / h;
      return SizedBox(
        width: w,
        height: h,
        child: ClipRect(
          child: ColorFiltered(
            colorFilter: _liveColour,
            child: OverflowBox(
              maxWidth: wide ? h * previewAspect : w,
              maxHeight: wide ? h : w / previewAspect,
              child: CameraPreview(controller),
            ),
          ),
        ),
      );
    }

    final short = width < height ? width : height;
    Widget framed(BoxBorder border) => Stack(children: [live(width, height), Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(border: border)))]);
    // The frame of the camera, live. The saved photo gets the full frame
    // from the photo engine. Videos never get one, so video mode does not
    // promise one either. Square instant shows its white border here, but
    // its square crop only happens on save.
    switch (_videoMode ? FrameKind.none : _filter.frame) {
      case FrameKind.golf:
        const gap = 3.0;
        Widget row() => Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [for (var i = 0; i < 2; i++) live((width - gap) / 2, (height - gap) / 2)]);
        return Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [row(), row()]);
      case FrameKind.threeD:
        return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [for (var i = 0; i < 2; i++) live((width - 4) / 2, height)]);
      case FrameKind.half:
        return Stack(children: [live(width, height), Center(child: Container(width: 4, height: height, color: Colors.black))]);
      case FrameKind.instant:
      case FrameKind.squareInstant:
        final side = BorderSide(color: Colors.white, width: short * 0.06);
        return framed(Border(left: side, right: side, top: side, bottom: BorderSide(color: Colors.white, width: short * 0.12)));
      case FrameKind.slide:
        return framed(Border.all(color: Colors.black, width: short * 0.08));
      case FrameKind.sprocket:
        final band = height * 0.08;
        Widget strip() => Container(
              height: band,
              color: Colors.black,
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [for (var i = 0; i < 8; i++) Container(width: band * 0.5, height: band * 0.5, color: Colors.white70)]),
            );
        return Stack(children: [live(width, height), Positioned(top: 0, left: 0, right: 0, child: strip()), Positioned(bottom: 0, left: 0, right: 0, child: strip())]);
      case FrameKind.none:
        return live(width, height);
    }
  }

  /// File format, then the switches worth a glance before a shot.
  Widget _topBar(String aspectLabel) {
    Widget quick(String tip, Widget icon, VoidCallback? onTap) => IconButton(
          tooltip: tip,
          constraints: const BoxConstraints.tightFor(width: 44, height: kTouch),
          padding: EdgeInsets.zero,
          icon: icon,
          onPressed: onTap,
        );
    const size = 20.0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Semantics(
          button: !_videoMode,
          label: _videoMode ? 'Video, 9 by 16' : 'Format, JPEG, up to ${_small ? 3 : 12} megapixels',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _videoMode || _busy ? null : _toggleFormat,
            child: SizedBox(
              width: 64,
              height: kTouch,
              child: Center(child: _videoMode ? FormatLabel(type: 'MP4', detail: aspectLabel) : FormatLabel(type: 'JPEG', detail: _small ? '3' : '12')),
            ),
          ),
        ),
        quick('Flash', _flashIcon(size, _flash == FlashMode.torch ? kActive : kInk), _busy ? null : _cycleFlash),
        if (!_videoMode) ...[
          quick('HDR', HdrGlyph(on: _hdrEnabled, size: 25), _busy ? null : () => setState(() => _hdrEnabled = !_hdrEnabled)),
          quick('Night Mode', GlyphIcon(Glyph.night, size: size, color: _nightMode ? kActive : kInk), _busy ? null : _toggleNight),
          if (_timerSeconds > 0) quick('Timer', _timerIcon(size + 1, kActive), _busy ? null : _cycleTimer),
        ],
      ],
    );
  }

  Widget _flashIcon(double size, Color color) => GlyphIcon(_flash == FlashMode.off ? Glyph.flashOff : Glyph.flash, size: size, color: color, auto: _flash == FlashMode.auto);

  Widget _timerIcon(double size, Color color) => _timerSeconds == 0
      ? GlyphIcon(Glyph.timer, size: size, color: color)
      : Container(
          width: size * 0.8,
          height: size * 0.8,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color, width: 1.4)),
          child: Text('$_timerSeconds', textScaler: TextScaler.noScaling, style: TextStyle(color: color, fontSize: size * 0.4, height: 1, fontWeight: FontWeight.w400)),
        );

  void _toggleFormat() {
    setState(() => _small = !_small);
    _showNotice(_small ? 'Photos up to 3 MP' : 'Photos up to 12 MP');
  }

  void _cycleTimer() => setState(() => _timerSeconds = switch (_timerSeconds) { 0 => 3, 3 => 10, _ => 0 });

  Widget _shutter() {
    final burst = _burst;
    return Semantics(
      label: _videoMode ? (_recording ? 'Stop recording' : 'Record') : 'Shutter',
      button: true,
      child: GestureDetector(
        onTap: _capture,
        onTapDown: (_) => _springShutter(0.92, buttonSpring),
        onTapUp: (_) => _springShutter(1.0, popSpring),
        onTapCancel: () => _springShutter(1.0, popSpring),
        child: AnimatedBuilder(
          animation: _shutterController,
          builder: (context, child) => Transform.scale(scale: _shutterController.value, child: child),
          child: SizedBox.square(
            dimension: 76,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF232324), border: Border.all(color: Colors.white.withValues(alpha: 0.38), width: 0.8))),
                // Fills up while several frames are taken.
                if (_busy && !_recording)
                  Positioned.fill(child: Padding(padding: const EdgeInsets.all(1.8), child: CircularProgressIndicator(strokeWidth: 2.6, color: kActive, value: burst == null ? null : burst.$1 / burst.$2))),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: _recording ? 32 : 65,
                  height: _recording ? 32 : 65,
                  decoration: BoxDecoration(
                    color: _videoMode ? const Color(0xFFE53935) : (_busy ? kInk.withValues(alpha: 0.6) : Colors.white),
                    borderRadius: BorderRadius.circular(_recording ? 8 : 32.5),
                  ),
                  child: _countdown > 0 ? const Icon(Icons.close_rounded, color: Colors.black, size: 30) : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _albumButton() {
    final latest = _latest;
    return Stack(
      alignment: Alignment.center,
      children: [
        RoundButton(
          label: 'Album',
          onTap: _recording
              ? null
              : () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AlbumPage(onImport: _importPhoto)));
                  // The newest photo may have been deleted there.
                  await _loadLatest();
                },
          onLongPress: _recording ? null : _importPhoto,
          child: latest == null || latest.path.endsWith('.mp4')
              ? Icon(latest == null ? Icons.photo_library_outlined : Icons.play_arrow_rounded, color: kInk, size: 20)
              : Image.file(
                  latest,
                  key: ValueKey('${latest.path} ${_editVersions[latest.path] ?? 0}'),
                  width: RoundButton.circle,
                  height: RoundButton.circle,
                  fit: BoxFit.cover,
                  cacheWidth: 200,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const Icon(Icons.photo_library_outlined, color: kInk, size: 24),
                ),
        ),
        if (_pendingSaves > 0) const IgnorePointer(child: SizedBox.square(dimension: RoundButton.circle + 2, child: CircularProgressIndicator(strokeWidth: 2, color: kActive))),
      ],
    );
  }

  Widget _filmStrip() {
    final films = RetroFilter.values.where((f) => (f.category == 'Video looks') == _videoMode).where((f) => f == _filter || !_hiddenFilters.contains(f));
    return GlassPanel(
      radius: 22,
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        height: 112,
        // Its own layer, so scrolling does not repaint the viewfinder.
        child: RepaintBoundary(
          child: ListView(
            controller: _stripController,
            physics: const BouncingScrollPhysics(),
            scrollCacheExtent: ScrollCacheExtent.pixels(600),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              // First, so all 39 cameras are one tap from here.
              Semantics(
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _openCameraManager,
                  child: SizedBox(
                    width: 76,
                    child: Column(
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), color: Colors.black.withValues(alpha: 0.35), border: Border.all(color: Colors.white24)),
                          child: const Icon(Icons.apps_rounded, color: kInk, size: 28),
                        ),
                        const SizedBox(height: 6),
                        const Text('All cameras', style: TextStyle(fontSize: 10, height: 1.4, fontWeight: FontWeight.w500, color: Colors.white70)),
                      ],
                    ),
                  ),
                ),
              ),
              for (final f in films)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: _cameraCard(filter: f, selected: f == _filter, thumb: _thumbs[f], onTap: () => _selectFilter(f)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _resetStyle() => setState(() {
        _padX = 0.5;
        _padY = 0.5;
        _temp = 0;
        _saturationAdjust = 0;
        _exposure = 0;
        _lutIntensity = 1.0;
      });

  Widget _panelButton(String label, IconData icon, VoidCallback onTap) => IconButton(
        tooltip: label,
        constraints: const BoxConstraints.tightFor(width: kTouch, height: kTouch),
        icon: Icon(icon, color: kInk, size: 22),
        onPressed: onTap,
      );

  Widget _stylePanel() {
    const pad = 132.0;
    Widget number(String name, String value) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(child: Text(name, style: const TextStyle(color: Colors.white70, fontSize: 12, letterSpacing: 0.8))),
              Text(value, style: const TextStyle(color: kInk, fontSize: 13, fontWeight: FontWeight.w600)),
            ],
          ),
        );
    String signed(double v) => '${v > 0.005 ? '+' : ''}${(v * 100).round()}';
    return GlassPanel(
      radius: 26,
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
      child: Row(
        children: [
          Semantics(
            label: 'Style pad. Sideways for colour, up and down for tone.',
            child: GestureDetector(
              onPanDown: (d) => _updatePad(d.localPosition, pad, pad),
              onPanUpdate: (d) => _updatePad(d.localPosition, pad, pad),
              child: Container(
                width: pad,
                height: pad,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF7C7C84), Color(0xFF2B2B30), Color(0xFF0A0A0A)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white24),
                ),
                child: Stack(
                  children: [
                    CustomPaint(size: const Size(pad, pad), painter: _DotsPainter(padX: _padX, padY: _padY)),
                    Positioned(
                      left: (_padX * pad - 11).clamp(0, pad - 24),
                      top: (_padY * pad - 11).clamp(0, pad - 24),
                      child: Container(width: 22, height: 22, decoration: const BoxDecoration(shape: BoxShape.circle, color: kInk, boxShadow: [BoxShadow(color: Colors.black38, blurRadius: 4)])),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Expanded(child: Text('STYLE', style: TextStyle(color: kInk, fontSize: 13, letterSpacing: 1.2, fontWeight: FontWeight.w600))),
                    _panelButton('Reset style', Icons.refresh_rounded, _resetStyle),
                    _panelButton('Close', Icons.close_rounded, () => _togglePanel(_Panel.styles)),
                  ],
                ),
                number('TONE', signed(_exposure)),
                number('COLOR', signed(_temp)),
                number('PALETTE', '${(_lutIntensity * 100).round()}'),
                Semantics(label: 'Palette strength', value: '${(_lutIntensity * 100).round()}%', child: _LutIntensityBar(value: _lutIntensity, onChanged: (v) => setState(() => _lutIntensity = v))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _exposurePanel() => GlassPanel(
        radius: 30,
        padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
        child: Row(
          children: [
            const GlyphIcon(Glyph.exposure, size: 22),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(trackHeight: 3, activeTrackColor: kActive, inactiveTrackColor: Colors.white24, thumbColor: kInk, tickMarkShape: SliderTickMarkShape.noTickMark),
                child: Slider(value: _exposure.clamp(-1, 1), min: -1, max: 1, divisions: 20, semanticFormatterCallback: (v) => v.toStringAsFixed(1), onChanged: (v) => setState(() => _exposure = v.abs() < 0.01 ? 0 : v)),
              ),
            ),
            SizedBox(width: 38, child: Text('${_exposure > 0.005 ? '+' : ''}${_exposure.toStringAsFixed(1)}', textAlign: TextAlign.center, style: const TextStyle(color: kInk, fontSize: 14, fontWeight: FontWeight.w600))),
            _panelButton('Close', Icons.close_rounded, () => _togglePanel(_Panel.exposure)),
          ],
        ),
      );

  /// All controls. The sheet stays open for switches and closes for the
  /// ones that open something else. Controls that videos ignore are
  /// dimmed in video mode.
  Widget _sheet(String aspectLabel, double height) {
    Widget Function(Color) glyph(Glyph g) => (c) => GlyphIcon(g, size: 35, color: c);
    void toggle(VoidCallback change) => setState(change);
    final photo = !_videoMode;
    final controls = [
      SheetControl(
        label: 'FLASH',
        icon: (c) => _flashIcon(34, c),
        active: _flash != FlashMode.off,
        lit: _flash == FlashMode.torch,
        value: switch (_flash) { FlashMode.off => 'Off', FlashMode.auto => 'Automatic', _ => 'On' },
        onTap: _cycleFlash,
      ),
      SheetControl(label: 'HDR', icon: (c) => HdrGlyph(on: _hdrEnabled, size: 36, color: c), active: _hdrEnabled, lit: false, value: _hdrEnabled ? 'Automatic' : 'Off', enabled: photo, onTap: () => toggle(() => _hdrEnabled = !_hdrEnabled)),
      SheetControl(label: 'GRAIN', icon: glyph(Glyph.grain), active: _grain, onTap: () => toggle(() => _grain = !_grain)),
      SheetControl(label: 'TIMER', icon: (c) => _timerIcon(35, c), active: _timerSeconds > 0, enabled: photo, value: _timerSeconds == 0 ? 'Off' : '$_timerSeconds seconds', onTap: _cycleTimer),
      SheetControl(label: 'EXPOSURE', icon: glyph(Glyph.exposure), active: _exposure != 0, value: _exposure.toStringAsFixed(1), onTap: () => _togglePanel(_Panel.exposure)),
      SheetControl(label: 'STYLES', icon: glyph(Glyph.styles), active: _temp != 0 || _lutIntensity != 1, onTap: () => _togglePanel(_Panel.styles)),
      SheetControl(label: 'ASPECT', icon: (c) => AspectGlyph(aspectLabel, size: 27, color: c), enabled: photo, value: aspectLabel, onTap: _cycleAspect),
      SheetControl(label: 'NIGHT MODE', icon: glyph(Glyph.night), active: _nightMode, enabled: photo, onTap: _toggleNight),
      SheetControl(label: 'GRID', icon: glyph(Glyph.grid), active: _grid, onTap: () => toggle(() => _grid = !_grid)),
      SheetControl(label: 'LEVEL', icon: glyph(Glyph.level), active: _level, onTap: () => toggle(() => _level = !_level)),
      SheetControl(label: 'FORMAT', icon: (_) => FormatLabel(type: 'JPEG', detail: _small ? '3' : '12'), enabled: photo, value: _small ? 'Up to 3 megapixels' : 'Up to 12 megapixels', onTap: _toggleFormat),
      SheetControl(
        label: 'LENSES',
        icon: glyph(Glyph.lenses),
        enabled: _cameras.isNotEmpty,
        onTap: () {
          _setMenu(false);
          _showLensPicker();
        },
      ),
    ];
    // Wide and even on a tall screen, closer together on a short one,
    // and only then does it scroll.
    const above = 46.0;
    const below = 30.0;
    final gap = ((height - above - below - 4 * SheetControl.height) / 3).clamp(14.0, 34.0);
    return GlassPanel(
      radius: 46,
      child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(19, above, 19, below),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var row = 0; row < controls.length; row += 3) ...[
                  if (row > 0) SizedBox(height: gap),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final c in controls.skip(row).take(3)) Expanded(child: c)]),
                ],
              ],
            ),
          ),
          Positioned(
            top: 9,
            left: 0,
            right: 0,
            child: Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(2)))),
          ),
        ],
      ),
    );
  }

  /// From the picture to the middle of the shutter, from there to the
  /// middle of the lower row, and from there to the bottom.
  static const double _toShutter = 53;
  static const double _toModes = 93;
  static const double _toBottom = 40;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final screen = media.size;
    final reduceMotion = media.disableAnimations;
    final full = screen.width / screen.height;
    // Videos are always recorded in 9:16, whatever the photo ratio is.
    final (ratio, aspectLabel) = _videoMode ? (0.5625, '9:16') : [..._aspects, (full, 'FULL')][_aspectIndex];
    // The controls keep their place for every ratio: right under where a
    // 3:4 picture ends. Spare height goes to the top first, and a short
    // screen moves the controls closer together.
    final free = screen.height - media.padding.vertical;
    final standard = screen.width / 0.75;
    const wanted = _toShutter + _toModes + _toBottom;
    final topBar = (free - standard - wanted).clamp(50.0, 80.0);
    final top = media.padding.top + topBar;
    final squeeze = ((free - topBar - standard) / wanted).clamp(0.88, 1.0);
    final controlsTop = (top + standard).clamp(0.0, screen.height - media.padding.bottom - wanted * squeeze);
    final controlsHeight = screen.height - media.padding.bottom - controlsTop;

    // Edge to edge. Tall ratios run on under the controls, all others
    // end above them.
    final double photoWidth;
    final double photoHeight;
    final double photoTop;
    if (ratio < 0.7) {
      photoHeight = (screen.width / ratio).clamp(0, screen.height).toDouble();
      photoWidth = photoHeight * ratio;
      photoTop = top < screen.height - photoHeight ? top : screen.height - photoHeight;
    } else {
      final room = controlsTop - top;
      photoHeight = screen.width / ratio < room ? screen.width / ratio : room;
      photoWidth = photoHeight * ratio;
      // The spare room under 3:4 is small and belongs to the controls.
      // Flatter pictures sit in the middle.
      photoTop = ratio < 0.8 ? top : top + (room - photoHeight) / 2;
    }
    final photoBottom = photoTop + photoHeight;
    final overlaps = photoBottom > controlsTop + 1;
    final overlayBottom = screen.height - (overlaps ? controlsTop : photoBottom) + 10;
    final sheetHeight = (free - 60).clamp(0.0, 546.0);
    final stops = zoomPresets(_minZoom, _maxZoom);

    final panel = switch (_panel) {
      _Panel.films => _filmStrip(),
      _Panel.styles => _stylePanel(),
      _Panel.exposure => _exposurePanel(),
      _Panel.none => ZoomStops(stops: stops, zoom: _zoomLevel, onPick: _setZoom),
    };

    // The controls have fixed places around the picture, so their text
    // follows the system size only part of the way.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.25,
      child: PopScope(
        // Back closes what is open first, instead of leaving the app.
        canPop: !_showMenu && _panel == _Panel.none,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_showMenu) {
            _setMenu(false);
          } else {
            setState(() => _panel = _Panel.none);
          }
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                left: (screen.width - photoWidth) / 2,
                top: photoTop,
                width: photoWidth,
                height: photoHeight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _panel == _Panel.none ? null : () => setState(() => _panel = _Panel.none),
                  onScaleStart: (_) => _zoomBase = _zoomLevel,
                  onScaleUpdate: (d) {
                    // The camera gets the newest zoom only, and the
                    // label rebuilds at most every 50ms.
                    final controller = _controller;
                    if (controller == null || !controller.value.isInitialized || d.pointerCount < 2) return;
                    final next = (_zoomBase * d.scale).clamp(_minZoom, _maxZoom);
                    _zoom.push(next);
                    final now = DateTime.now();
                    if (now.difference(_lastZoomAt).inMilliseconds >= 50 || (next - _zoomLevel).abs() > 0.5) {
                      _lastZoomAt = now;
                      setState(() => _zoomLevel = next);
                    } else {
                      _zoomLevel = next;
                    }
                  },
                  onScaleEnd: (_) => setState(() {}),
                  child: ClipRect(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RepaintBoundary(child: _preview(photoWidth, photoHeight)),
                        if (_error == null && _grid) const GridLines(),
                        if (_error == null && _level) FadeTransition(opacity: _sheetClosed, child: LevelLine(source: widget.testTilt)),
                        if (_countdown > 0)
                          Center(child: Text('$_countdown', style: const TextStyle(fontSize: 110, fontWeight: FontWeight.w500, shadows: [Shadow(blurRadius: 24, color: Colors.black54)]))),
                      ],
                    ),
                  ),
                ),
              ),
              // Keeps white text readable on a picture that runs under it.
              if (overlaps)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: controlsHeight + media.padding.bottom + 70,
                  child: const IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xB3000000)])))),
                ),
              if (photoTop < top - 1)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: top + 30,
                  child: const IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Colors.transparent, Color(0xA6000000)])))),
                ),
              Positioned(left: 0, right: 0, top: media.padding.top, height: topBar, child: _topBar(aspectLabel)),
              Positioned(
                left: 0,
                right: 0,
                top: (photoTop < top ? top : photoTop) + 14,
                child: Center(
                  child: _recording
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(color: const Color(0xFFE53935), borderRadius: BorderRadius.circular(16)),
                          child: _RecTimer(start: _recordStart!),
                        )
                      : AnimatedSwitcher(
                          duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 160),
                          child: _burst == null && _notice == null
                              ? const SizedBox.shrink()
                              : Container(
                                  key: ValueKey(_burst == null ? _notice : 'burst'),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(18)),
                                  child: Text(_burst == null ? _notice! : 'Hold still', style: const TextStyle(color: kInk, fontSize: 14, height: 1.3, fontWeight: FontWeight.w600)),
                                ),
                        ),
                ),
              ),
              Positioned(
                left: 8,
                right: 8,
                bottom: overlayBottom,
                child: FadeTransition(
                  opacity: _sheetClosed,
                  child: AnimatedSwitcher(
                  duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (child, previous) => Stack(alignment: Alignment.bottomCenter, children: [...previous, ?child]),
                  transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero).animate(animation), child: child)),
                  child: KeyedSubtree(key: ValueKey(_panel), child: _error == null || _panel != _Panel.none ? panel : const SizedBox.shrink()),
                ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: controlsTop,
                height: controlsHeight,
                child: FadeTransition(
                  opacity: _sheetClosed,
                  child: Center(
                    child: SizedBox(
                      width: screen.width < 420 ? screen.width : 420,
                      child: Stack(
                        children: [
                          _controlRow(_toShutter * squeeze, [
                            _whileIdle(
                              RoundButton(
                                label: 'Cameras',
                                active: _panel == _Panel.films,
                                onTap: () => _togglePanel(_Panel.films),
                                onLongPress: _openCameraManager,
                                child: GlyphIcon(Glyph.film, size: 25, color: _panel == _Panel.films ? kActive : kInk),
                              ),
                            ),
                            _shutter(),
                            _whileIdle(RoundButton(label: 'Controls', onTap: () => _setMenu(!_showMenu), child: const GlyphIcon(Glyph.controls, size: 25))),
                          ]),
                          _controlRow((_toShutter + _toModes) * squeeze, [
                            _whileIdle(_albumButton()),
                            Flexible(child: _whileIdle(ModeSwitch(mode: _mode, onChanged: _setMode))),
                            _whileIdle(RoundButton(label: 'Switch camera', onTap: _flipCamera, child: const GlyphIcon(Glyph.flip, size: 27))),
                          ]),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              AnimatedBuilder(
                animation: _menuController,
                builder: (context, sheet) {
                  final open = _menuController.value;
                  // A closed sheet must not stay in the tree, or it would
                  // swallow taps meant for the controls under it.
                  if (open <= 0.01) return const SizedBox.shrink();
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: GestureDetector(onTap: () => _setMenu(false), behavior: HitTestBehavior.opaque),
                      ),
                      Align(alignment: Alignment.bottomCenter, child: FractionalTranslation(translation: Offset(0, 1 - open), child: sheet)),
                    ],
                  );
                },
                child: GestureDetector(
                  onVerticalDragUpdate: (d) => _menuController.value -= (d.primaryDelta ?? 0) / 520,
                  onVerticalDragEnd: (d) => _setMenu((d.primaryVelocity ?? 0) < 500 && _menuController.value > 0.7),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 460, maxHeight: sheetHeight + media.padding.bottom + 8),
                    child: Padding(padding: EdgeInsets.fromLTRB(8, 0, 8, media.padding.bottom + 8), child: _sheet(aspectLabel, sheetHeight)),
                  ),
                ),
              ),
            ],
          ),
      ),
      ),
    );
  }

  /// The glass shows what is behind it, so everything the sheet slides
  /// over fades out and only the picture is left.
  late final Animation<double> _sheetClosed = ReverseAnimation(_menuController);

  /// Three things side by side, their middle at [middle].
  Widget _controlRow(double middle, List<Widget> children) => Positioned(
        left: 26,
        right: 26,
        top: middle - 40,
        height: 80,
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: children),
      );

  /// Dimmed and out of reach while a video records: a change would not
  /// reach the recording any more.
  Widget _whileIdle(Widget child) => IgnorePointer(ignoring: _recording, child: AnimatedOpacity(duration: const Duration(milliseconds: 150), opacity: _recording ? 0.3 : 1, child: child));
}

/// LUT slider row for Darkroom. Public so widget tests in another
/// library can pump it: helpers used by tests are public, as with
/// capturedMillis and atomicReplaceVideo.
/// The row owns its drag value, so the thumb and the percent label
/// move at pointer speed while the parent page is NOT rebuilt on
/// every move: the parent only stores the value and schedules a
/// debounced reprocess, then rebuilds once on drag end. That is
/// what makes the slider feel smooth where the old row rebuilt the
/// whole Darkroom page on every pointer event.
class LutIntensityRow extends StatefulWidget {
  const LutIntensityRow({super.key, required this.value, required this.onChanged, required this.onChangeEnd});
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;
  @override
  State<LutIntensityRow> createState() => _LutIntensityRowState();
}

class _LutIntensityRowState extends State<LutIntensityRow> {
  late double _value = widget.value;

  @override
  void didUpdateWidget(LutIntensityRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && widget.value != _value) {
      _value = widget.value;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: 40, child: Text('LUT')),
        Expanded(
          child: Semantics(
            label: 'LUT intensity',
            value: '${(_value * 100).round()}%',
            child: _LutIntensityBar(
            value: _value,
            onChanged: (v) {
              setState(() => _value = v);
              widget.onChanged(v);
            },
            // Report the row's own latest value, not the bar's
            // widget value: if frames are dropped at release, the
            // bar can still hold a stale value while _value is
            // already the latest drag position.
            onChangeEnd: (_) => widget.onChangeEnd(_value),
            ),
          ),
        ),
        SizedBox(width: 44, child: Text('${(_value * 100).round()}%', textAlign: TextAlign.right)),
      ],
    );
  }
}

class _LutIntensityBar extends StatelessWidget {
  const _LutIntensityBar({required this.value, required this.onChanged, this.onChangeEnd});
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        return GestureDetector(
          onPanDown: (d) => onChanged((d.localPosition.dx / w).clamp(0.0, 1.0)),
          onPanUpdate: (d) => onChanged((d.localPosition.dx / w).clamp(0.0, 1.0)),
          onPanEnd: (_) => onChangeEnd?.call(value),
          onPanCancel: () => onChangeEnd?.call(value),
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
  // A saved photo already has its film look, so editing starts at LUT 0:
  // adding a date stamp must not also recolour it. Picking a filter
  // brings the LUT to full.
  late double _lutIntensity = widget.startOriginal ? 0 : widget.lutIntensity;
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
  bool _grainEnabled = true;
  bool _busy = false;
  bool _saving = false;
  bool _touched = false;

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
    _touched = true;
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
      'grain': _grainEnabled,
      // Re-editing a saved photo re-applies grain on top of grain the
      // photo already carries, so edit mode runs at half grain.
      'grainScale': widget.existingPath != null ? 0.5 : 1.0,
    };
  }

  Future<void> _preparePreview() async {
    try {
      final preview = await compute(downscaleIsolateJob, widget.originalBytes);
      if (!mounted) return;
      setState(() => _previewBytes = preview);
      await _reprocess();
    } catch (_) {
      // Downscale failure (corrupt bytes) leaves the full-resolution
      // original on screen instead of an unhandled error from
      // initState; _reprocess will report its own failure if the
      // full process also fails.
      if (mounted) setState(() => _previewBytes = widget.originalBytes);
    }
  }

  // Edit mode only: downscale for later processing, but do not
  // reprocess yet, so the preview stays the saved photo until the
  // user actually changes a filter, slider, or switch.
  Future<void> _preparePreviewOnly() async {
    try {
      final preview = await compute(downscaleIsolateJob, widget.originalBytes);
      if (!mounted) return;
      setState(() => _previewBytes = preview);
    } catch (_) {
      if (mounted) setState(() => _previewBytes = widget.originalBytes);
    }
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
    } catch (e) {
      // A corrupt or unprocessable photo must not crash Darkroom:
      // the old code had try/finally with no catch, so a compute
      // failure travelled up through unawaited callers (initState,
      // the 100ms debounce) as an unhandled async error. Keep the
      // last good preview and tell the user, instead of a red
      // screen or a silent freeze.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not process this photo: $e')));
      }
    } finally {
      _processing = false;
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDouble() async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      final bytes = await capImageBytes(await picked.readAsBytes());
      final preview = await compute(downscaleIsolateJob, bytes);
      if (!mounted) return;
      setState(() {
        _touched = true;
        _doubleBytes = bytes;
        _previewDoubleBytes = preview;
      });
      await _reprocess();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not use that photo: $e')));
      }
    }
  }

  Future<void> _save() async {
    // Double-tap guard (checklist step 35). Its own flag, because _busy
    // is also set while a preview renders, and a Save tapped in that
    // moment used to do nothing at all.
    if (_saving) return;
    if (widget.existingPath != null && !_touched) {
      // Nothing changed, so there is nothing to write. This used to
      // apply a filter that the untouched preview never showed.
      Navigator.of(context).pop(false);
      return;
    }
    setState(() => _saving = true);
    try {
      // Cap the source first: edit-mode originals include photos
      // saved before any cap existed, and saving those at full
      // resolution would repeat the oversized-input problem. Very
      // large edits therefore save at the capped size; ordinary
      // photos pass through the fast header path unchanged.
      final saveSource = await capImageBytes(widget.originalBytes);
      // Same full-resolution settings as the preview, on an isolate,
      // so Save does not freeze the UI while a full phone photo processes.
      final bytes = await compute(darkroomIsolateJob, _darkroomJob(saveSource, _doubleBytes));
      final existing = widget.existingPath;
      if (existing != null) {
        // Edit mode: overwrite the saved photo in place, then pop
        // back to the viewer, which reloads it. The phone Photos
        // copy is not overwritten (the gallery API only adds new
        // copies), so the viewer offers Save to Photos to export
        // the edited version as a new copy.
        await writeFileAtomically(File(existing), bytes);
        _editVersions[existing] = (_editVersions[existing] ?? 0) + 1;
        // Same file name, new picture: drop the cached old one.
        PaintingBinding.instance.imageCache
          ..clear()
          ..clearLiveImages();
        albumRevision.value++;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to Album')));
          Navigator.of(context).pop(true);
        }
        return;
      }
      final dir = await _galleryDir();
      final name = 'retro_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final dest = File('${dir.path}/$name');
      await writeFileAtomically(dest, bytes);
      albumRevision.value++;
      final savedToPhotos = await _savePhotoToPhoneGallery(dest.path);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(savedToPhotos ? 'Saved to Album and Photos' : 'Saved to Album')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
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
    return PopScope(
      // Leaving mid-save would hide whether the edit was written.
      canPop: !_saving,
      child: Scaffold(
      appBar: AppBar(
        title: Text(_lutIntensity > 0 ? 'Darkroom - ${_filter.label}' : 'Darkroom'),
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
                        // Keep the old frame until the new one is decoded,
                        // instead of flashing black on every change.
                        Image.memory(_shown!, fit: BoxFit.contain, gaplessPlayback: true),
                        if (_busy || _saving)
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
            child: LutIntensityRow(
              value: _lutIntensity,
              onChanged: (v) {
                _lutIntensity = v;
                _scheduleReprocess();
              },
              onChangeEnd: (v) {
                setState(() => _lutIntensity = v);
                _reprocess();
              },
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
                final selected = f == _filter && _lutIntensity > 0;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(f.label),
                    selected: selected,
                    selectedColor: Colors.amber.shade300,
                    labelStyle: TextStyle(color: selected ? Colors.black : Color(0xFFF2F2F7)),
                    onSelected: (_) {
                      setState(() {
                        _filter = f;
                        if (_lutIntensity == 0) _lutIntensity = 1.0;
                      });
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
                _effectSwitch('Grain', _grainEnabled, (v) => setState(() => _grainEnabled = v)),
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
                  child: ElevatedButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save), label: Text(widget.existingPath != null ? 'Save changes' : 'Save to Album')),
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
          ListTile(title: Text('v46 - Cleaner photos, new viewfinder'), subtitle: Text('Photos in dim rooms are much cleaner: Camellia takes several frames, lines them up, and removes noise before it adds film grain. Hold still until the ring around the shutter is full. Night has its own place next to Photo and uses six frames. The viewfinder is new: a larger picture, zoom stops, a level line, quick switches on top, and every control on one sheet of glass. New there: automatic flash, a Grain switch, a 10 second timer, and a smaller photo format. Your cameras are one tap to the left of the shutter, and Import is now in the Album.')),
          ListTile(title: Text('v45 - Faster, cleaner, safer'), subtitle: Text('Photos save in the background, so the shutter is ready again right away. HDR takes extra frames only when a scene needs them and ignores things that moved. Night Mode now combines four frames for less noise. Photos taken with the phone held sideways are saved the right way up, and saved videos match their preview.')),
          ListTile(title: Text('v44 - Aligned HDR'), subtitle: Text('HDR frames are aligned before they are combined, so hand shake no longer blurs edges.')),
          ListTile(title: Text('v43 - Smoother still'), subtitle: Text('Faster photo saves and a smoother viewfinder and filter strip.')),
          ListTile(title: Text('v42 - HDR and smoother camera'), subtitle: Text('3-frame HDR capture, sharper photos, calmer zoom, and 120 Hz kept when you return to the app.')),
          ListTile(title: Text('v41 - Sharper photos'), subtitle: Text('Photos are taken at the highest practical resolution and stay much clearer.')),
          ListTile(title: Text('v40 - Softer grain'), subtitle: Text('Softer film grain with a Grain switch in Darkroom, a smooth LUT slider, and a named lens picker.')),
          ListTile(title: Text('Privacy'), subtitle: Text('Camellia works fully on your device. No account, no analytics, no photos leave your phone, and audio is never recorded.')),
          ListTile(title: Text('v3 - Collage and more filters'), subtitle: Text('39 filters, a Collage composer, and this page.')),
          ListTile(title: Text('v2 - Picker, Viewfinder, Darkroom'), subtitle: Text('Camera picker by category, large viewfinder, Darkroom reprocessing, and Album.')),
          ListTile(title: Text('v1 - First camera'), subtitle: Text('Camera, six original filters, date stamp, double exposure, and gallery.')),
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
  bool _creating = false;
  // Listed once per change, not on every tap.
  late Future<List<File>> _filesFuture = _files();

  Future<List<File>> _files() async {
    final dir = await _galleryDir();
    final list = dir.listSync().whereType<File>().where((f) => isAlbumFile(f.path) && f.path.toLowerCase().endsWith('.jpg')).toList();
    list.sort((a, b) => modifiedMillis(b).compareTo(modifiedMillis(a)));
    return list;
  }

  Future<void> _create(List<File> files) async {
    final chosen = files.where((f) => _selected.contains(f.path)).toList();
    if (chosen.length < 2 || _creating) return;
    setState(() => _creating = true);
    try {
      final bytes = <Uint8List>[];
      for (final f in chosen) {
        bytes.add(await capImageBytes(await f.readAsBytes()));
      }
      // On an isolate: this used to freeze the whole app for as long as
      // it took to decode every chosen photo.
      final collage = await compute(makeCollage, bytes);
      final dir = await _galleryDir();
      final dest = File('${dir.path}/collage_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await writeFileAtomically(dest, collage);
      albumRevision.value++;
      final savedToPhotos = await _savePhotoToPhoneGallery(dest.path);
      if (mounted) {
        setState(() {
          _result = collage;
          _filesFuture = _files();
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(savedToPhotos ? 'Saved to Album and Photos' : 'Saved to Album')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not create collage: $e')));
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Collage'), backgroundColor: Colors.black),
      body: FutureBuilder<List<File>>(
        future: _filesFuture,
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
                          // Decode at tile size, not full resolution:
                          // grid tiles used to decode whole 4000px
                          // photos for every visible cell.
                          Image.file(file, fit: BoxFit.cover, cacheWidth: 400, semanticLabel: 'Photo'),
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
                  onPressed: _selected.length >= 2 && !_creating ? () => _create(files) : null,
                  icon: const Icon(Icons.grid_view),
                  label: Text(_creating ? 'Creating...' : 'Create collage'),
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
  const AlbumPage({super.key, this.onImport});

  /// Adds a photo from the phone with the camera and style in use.
  final VoidCallback? onImport;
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
  // Cached list future: the old code called _loadAllFiles() in the
  // FutureBuilder, so every rebuild re-listed the directory on the
  // UI thread. Reload only when the list can actually have changed.
  Future<List<File>>? _filesFuture;

  void _refreshFiles() {
    if (mounted) setState(() => _filesFuture = _loadAllFiles());
  }

  /// A selection must only hold what the user can see, or Delete would
  /// remove photos that a new filter has hidden.
  void _setFilter(_GalleryFilter filter) => setState(() {
        _filter = filter;
        _selected.clear();
      });

  @override
  void dispose() {
    albumRevision.removeListener(_refreshFiles);
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    albumRevision.addListener(_refreshFiles);
    _filesFuture = _loadAllFiles();
    _loadFavoriteNames().then((names) {
      if (mounted) setState(() => _favorites = names);
    });
  }

  Future<List<File>> _loadAllFiles() async {
    final dir = await _galleryDir();
    var list = dir.listSync().whereType<File>().where((f) => isAlbumFile(f.path)).toList();
    final times = {for (final f in list) f.path: _sort == _GallerySort.added ? modifiedMillis(f) : capturedMillis(f)};
    list.sort((a, b) {
      // One file deleted or changed mid-sort must not fail the whole
      // Album list: the old direct statSync threw, and the
      // FutureBuilder showed an error instead of the other photos.
      final av = times[a.path]!;
      final bv = times[b.path]!;
      return _newestFirst ? bv.compareTo(av) : av.compareTo(bv);
    });
    return list;
  }

  Future<void> _confirmAndDeleteSelected() async {
    // Select-mode delete used to run on a single tap with no
    // confirmation: one mis-tap permanently lost several photos.
    final count = _selected.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(count == 1 ? 'Delete 1 item?' : 'Delete $count items?'),
        content: const Text('This removes them from the Camellia Album. Copies in phone Photos, if you saved them there, are not deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Delete', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final dir = await _galleryDir();
      for (final name in _selected.toList()) {
        final file = File('${dir.path}/$name');
        if (await file.exists()) await file.delete();
      }
      final names = _favorites..removeAll(_selected);
      await _saveFavoriteNames(names);
      if (mounted) {
        _favorites = names;
        _selected.clear();
        _selectMode = false;
        _refreshFiles();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not delete: $e')));
      }
    }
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
              item('Date Added', _sort == _GallerySort.added, () {
                _sort = _GallerySort.added;
                _refreshFiles();
              }),
              item('Date Captured', _sort == _GallerySort.captured, () {
                _sort = _GallerySort.captured;
                _refreshFiles();
              }),
              const Divider(color: Colors.white24),
              item('All Items', _filter == _GalleryFilter.all, () => _setFilter(_GalleryFilter.all)),
              item('Photos', _filter == _GalleryFilter.photos, () => _setFilter(_GalleryFilter.photos)),
              item('Videos', _filter == _GalleryFilter.videos, () => _setFilter(_GalleryFilter.videos)),
              item('Favorites', _filter == _GalleryFilter.favorites, () => _setFilter(_GalleryFilter.favorites)),
              item('Collages', _filter == _GalleryFilter.collages, () => _setFilter(_GalleryFilter.collages)),
              const Divider(color: Colors.white24),
              const Padding(padding: EdgeInsets.fromLTRB(16, 4, 16, 4), child: Text('View Options', style: TextStyle(color: Colors.white70))),
              item('Grid: 3 across', _columns == 3, () => setState(() => _columns = 3)),
              item('Grid: 4 across', _columns == 4, () => setState(() => _columns = 4)),
              item('Newest first', _newestFirst, () {
                _newestFirst = true;
                _refreshFiles();
              }),
              item('Oldest first', !_newestFirst, () {
                _newestFirst = false;
                _refreshFiles();
              }),
              const Divider(color: Colors.white24),
              item('Remove Filter', _filter == _GalleryFilter.all && _sort == _GallerySort.added && _newestFirst && _columns == 3, () {
                _filter = _GalleryFilter.all;
                _selected.clear();
                _sort = _GallerySort.added;
                _newestFirst = true;
                _columns = 3;
                _refreshFiles();
              }),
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
        future: _filesFuture,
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
                                  await Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => GalleryViewerPage(files: files, initialIndex: i)));
                                  // Always reload: the system back gesture
                                  // returns no result, and the Album then
                                  // kept deleted photos and old favorites,
                                  // and could write those old favorites back.
                                  final names = await _loadFavoriteNames();
                                  if (context.mounted) {
                                    _favorites = names;
                                    _refreshFiles();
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
                                        child: const Center(child: Icon(Icons.play_circle_fill, size: 40, color: Colors.white70, semanticLabel: 'Video')),
                                      )
                                    else
                                      Image.file(file, key: ValueKey('${file.path}-${_editVersions[file.path]}'), fit: BoxFit.cover, cacheWidth: 400, semanticLabel: 'Photo'),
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
                            if (widget.onImport != null) ...[
                              Tooltip(
                                message: 'Import photo',
                                child: GestureDetector(
                                  onTap: widget.onImport,
                                  child: const LiquidGlassContainer(
                                    borderRadius: 18,
                                    blur: 20,
                                    child: SizedBox(width: 36, height: 36, child: Icon(Icons.add_photo_alternate_outlined, color: Colors.white, size: 20)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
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
                                    onChanged: (v) => setState(() {
                                      _searchQuery = v;
                                      _selected.clear();
                                    }),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => setState(() {
                                    _searchActive = false;
                                    _selected.clear();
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
                              onPressed: _selected.isEmpty ? null : _confirmAndDeleteSelected,
                              child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
                            ),
                            TextButton(
                              onPressed: _selected.isEmpty
                                  ? null
                                  : () async {
                                      // A copy: changing the selection while
                                      // this runs used to break the loop.
                                      final names = _selected.toList();
                                      setState(() {
                                        _selected.clear();
                                        _selectMode = false;
                                      });
                                      final dir = await _galleryDir();
                                      var saved = 0;
                                      for (final name in names) {
                                        final path = '${dir.path}/$name';
                                        final ok = name.toLowerCase().endsWith('.mp4') ? await _saveVideoToPhoneGallery(path) : await _savePhotoToPhoneGallery(path);
                                        if (ok) saved++;
                                      }
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved $saved of ${names.length} to Photos')));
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
                                : Image.file(cover, fit: BoxFit.cover, cacheWidth: 128),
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
  bool _saving = false;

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
    });
    await _saveFavoriteNames(_favorites);
  }

  Future<void> _deleteCurrent() async {
    // Delete used to run on a single tap with no confirmation and
    // no error handling: one mis-tap permanently lost the internal
    // copy. Confirm first, and never crash on a vanished file.
    // Fixed before the dialog, so nothing can change what it refers to.
    final file = _files[_index];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(file.path.toLowerCase().endsWith('.mp4') ? 'Delete this video?' : 'Delete this photo?'),
        content: const Text('This removes it from the Camellia Album. A copy in phone Photos, if you saved one there, is not deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Delete', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      if (await file.exists()) await file.delete();
      final names = _favorites..remove(_baseName(file));
      await _saveFavoriteNames(names);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not delete: $e')));
      }
    }
  }

  Future<void> _saveCurrent() async {
    // Double-tap guard (checklist step 35): saving twice would leave
    // two copies in phone Photos.
    if (_saving) return;
    _saving = true;
    try {
      final file = _files[_index];
      final isVideo = file.path.toLowerCase().endsWith('.mp4');
      final ok = isVideo ? await _saveVideoToPhoneGallery(file.path) : await _savePhotoToPhoneGallery(file.path);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'Saved to Photos' : 'Could not save to Photos')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save to Photos: $e')));
      }
    } finally {
      _saving = false;
    }
  }

  Future<void> _editCurrent() async {
    try {
      final file = _files[_index];
      if (file.path.toLowerCase().endsWith('.mp4')) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => DarkroomPage(
          originalBytes: bytes,
          filter: RetroFilter.classicSLR,
          existingPath: file.path,
          startOriginal: true,
        ),
      ),
    );
      if (saved == true && mounted) {
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open editor: $e')));
      }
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
          onPressed: () => Navigator.of(context).pop(),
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
                child: Center(child: Image.file(item, key: ValueKey('${item.path}-${_editVersions[item.path]}'), fit: BoxFit.contain, semanticLabel: 'Photo')),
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
    _controller.addListener(_onPlayback);
    _controller.initialize().then((_) {
      if (mounted) {
        setState(() => _ready = true);
        _controller.play();
      }
    }).catchError((e) {
      if (mounted) setState(() => _error = 'Video failed to play: $e');
    });
  }

  bool _playing = false;

  /// Shows the play button again when the video reaches its end.
  void _onPlayback() {
    final playing = _controller.value.isPlaying;
    if (mounted && playing != _playing) setState(() => _playing = playing);
  }

  @override
  void dispose() {
    _controller.removeListener(_onPlayback);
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

