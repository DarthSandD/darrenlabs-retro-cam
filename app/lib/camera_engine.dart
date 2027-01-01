import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'filters.dart';

/// The settings a photo is developed with, frozen when the shutter is
/// pressed. Processing runs later, and reading live viewfinder state
/// then would give the photo whatever filter is selected by that time.
class PhotoSettings {
  const PhotoSettings({
    required this.filter,
    this.temp = 0,
    this.tint = 0,
    this.exposure = 0,
    this.saturation = 0,
    this.lut = 1.0,
    this.aspect,
    this.quarterTurns = 0,
    this.night = false,
    this.grain = true,
    this.denoise = true,
    this.small = false,
  });
  final RetroFilter filter;
  final double temp;
  final double tint;
  final double exposure;
  final double saturation;
  final double lut;
  final double? aspect;
  final int quarterTurns;
  final bool night;

  /// The film grain of the chosen camera.
  final bool grain;

  /// Off for imports: they come from anywhere, already finished.
  final bool denoise;

  /// The smaller of the two photo sizes.
  final bool small;

  /// Longest edge of the saved photo: 4000 by 3000 is 12 megapixels,
  /// 2000 by 1500 is 3.
  int get maxDim => small ? 2000 : 4000;

  /// Night shots average several frames, so their shadows are clean
  /// enough to lift further.
  double get tone => night ? 1.5 : 1.0;
}

const MethodChannel _nativeChannel = MethodChannel('com.darrenlabs.retrocam/native');

/// Develop camera files into one JPEG at [outPath] with the native
/// engine. The first path is the base photo, the rest are extra HDR or
/// night frames. False means the caller should use the Dart path.
Future<bool> nativeDevelop(List<String> frames, String outPath, PhotoSettings s) async {
  try {
    final used = await _nativeChannel.invokeMethod<int>('developPhoto', <String, Object?>{
      'frames': frames,
      'out': outPath,
      'aspect': s.aspect,
      'turns': s.quarterTurns,
      'maxDim': s.maxDim,
      'tone': s.tone,
      'sharpen': 0.35,
      'denoise': s.denoise,
      ...nativeLook(s.filter, tempAdjust: s.temp, tintAdjust: s.tint, exposureAdjust: s.exposure, saturationAdjust: s.saturation, lutIntensity: s.lut, grainEnabled: s.grain),
    });
    return used != null && await File(outPath).exists();
  } catch (_) {
    return false;
  }
}

/// Clockwise quarter turns the phone is held at. 0 when unknown.
Future<int> nativeDeviceTurns() async {
  try {
    return await _nativeChannel.invokeMethod<int>('deviceTurns') ?? 0;
  } catch (_) {
    return 0;
  }
}

/// What the first frame says about a scene. [brightness] is the average
/// from 0 to 255, [iso] how far the camera turned its sensor up.
class SceneStats {
  const SceneStats({required this.highlights, required this.shadows, required this.brightness, this.iso});
  final double highlights;
  final double shadows;
  final double brightness;
  final int? iso;
}

Future<SceneStats?> nativeSceneStats(String path) async {
  try {
    final stats = await _nativeChannel.invokeMapMethod<String, double>('exposureStats', {'path': path});
    if (stats == null) return null;
    return SceneStats(
      highlights: stats['highlights'] ?? 0,
      shadows: stats['shadows'] ?? 0,
      brightness: stats['brightness'] ?? 128,
      iso: stats['iso']?.round(),
    );
  } catch (_) {
    return null;
  }
}

/// The frames to take after the first one, as EV offsets. 0 is the same
/// exposure again.
///
/// Noise decides first. Indoors a phone turns its sensor up, and every
/// frame is noisy, whether or not anything is blown out. Averaging more
/// frames of the same exposure is what removes that noise. v45 only
/// looked at clipping, so a dim wall got a single noisy frame.
///
/// A darker frame is added when highlights are blown out. A brighter one
/// helps deep shadows in daylight only: in dim light it would need a
/// shutter time that a hand cannot hold.
List<double> extraFrames(SceneStats? scene, {required bool hdr, required bool night, double minEv = 0, double maxEv = 0}) {
  if (!hdr && !night) return const [];
  final iso = scene?.iso;
  final int same;
  if (night) {
    same = 5;
  } else if (scene == null) {
    same = 2;
  } else if (iso != null) {
    same = iso >= 400 ? 3 : (iso >= 125 ? 2 : 0);
  } else {
    // Without an ISO, a photo this dark was taken in dim light.
    same = scene.brightness < 115 ? 3 : 0;
  }
  final ev = [
    if (hdr && (scene == null || scene.highlights > 0.005)) -1.5,
    if (hdr && same == 0 && scene!.shadows > 0.08) 1.5,
  ];
  return [
    for (var i = 0; i < same; i++) 0,
    // A phone that cannot move at least half a stop gains nothing.
    ...ev.map((e) => e.clamp(minEv, maxEv).toDouble()).where((e) => e.abs() >= 0.5),
  ];
}

const EventChannel _tiltChannel = EventChannel('com.darrenlabs.retrocam/native/tilt');

/// Clockwise degrees the phone is turned, null while it points at the
/// floor or the sky. Phones without the sensor give an empty stream.
Stream<double?> nativeTilt() => _tiltChannel.receiveBroadcastStream().map((v) => (v as num?)?.toDouble());

/// Degrees from the nearest level position, upright or on a side.
double offLevel(double tilt) => tilt - (tilt / 90).roundToDouble() * 90;

/// Zoom chips for the range a lens reports. Phones with an ultra-wide
/// usually report a minimum like 0.6, not 0.5, so that end of the
/// range is offered as it is. A fixed 0.5 was filtered out, and the
/// ultra-wide lens never showed up.
List<double> zoomPresets(double min, double max) {
  return [
    if (min < 0.95) min,
    for (final p in const [1.0, 2.0, 3.0, 5.0, 10.0])
      if (p >= min - 0.01 && p <= max + 0.01) p,
  ];
}

/// The zoom chip that is lit: the last one the zoom has reached.
int activeZoomPreset(List<double> presets, double zoom) {
  final i = presets.lastIndexWhere((p) => p <= zoom + 0.01);
  return i < 0 ? 0 : i;
}

/// Short zoom label: .6, 1, 2.4. Only the lit chip carries the x.
String zoomLabel(double zoom, {bool active = false}) {
  var text = zoom.toStringAsFixed(1);
  if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
  if (text.startsWith('0.')) text = text.substring(1);
  return active ? '$text\u00D7' : text;
}

/// Runs async work for the newest value only. Values that arrive while
/// one is running replace each other, so a fast pinch never queues up
/// dozens of camera calls. Errors are dropped: the next value retries.
class LatestOnly<T extends Object> {
  LatestOnly(this._run);
  final Future<void> Function(T value) _run;
  T? _next;
  bool _running = false;

  Future<void> push(T value) async {
    _next = value;
    if (_running) return;
    _running = true;
    try {
      while (_next != null) {
        final current = _next!;
        _next = null;
        try {
          await _run(current);
        } catch (_) {}
      }
    } finally {
      _running = false;
    }
  }
}

/// Runs jobs one after another. A failed job does not stop the next.
class SerialQueue {
  Future<void> _tail = Future<void>.value();

  Future<T> add<T>(Future<T> Function() job) {
    final result = _tail.then((_) => job());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }
}

/// Write a file so that it is either complete or not there at all. A
/// crash or full disk halfway leaves the previous file untouched,
/// which matters most for Darkroom, where Save replaces a photo.
Future<void> writeFileAtomically(File dest, Uint8List bytes) async {
  final tmp = File('${dest.path}.tmp');
  try {
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(dest.path);
  } catch (_) {
    if (await tmp.exists()) await tmp.delete();
    rethrow;
  }
}

/// Move a finished recording over [dest]. Rename replaces the target in
/// one step, so there is no moment without a playable file. False when
/// the original was kept. If [dest] is gone, the user deleted it while
/// the filter ran, and it stays deleted.
Future<bool> atomicReplaceVideo(File dest, File filtered) async {
  try {
    if (await dest.exists()) {
      await filtered.rename(dest.path);
      return true;
    }
  } catch (_) {}
  try {
    if (await filtered.exists()) await filtered.delete();
  } catch (_) {}
  return false;
}

/// Older versions swapped a filtered video in through a .bak file. If
/// the app died in between, the only copy stayed under that name,
/// invisible to the Album. Put those back. Nothing is deleted.
Future<int> recoverStrandedVideos(Directory dir) async {
  var recovered = 0;
  await for (final entry in dir.list()) {
    if (entry is! File || !entry.path.endsWith('.mp4.bak')) continue;
    final dest = File(entry.path.substring(0, entry.path.length - 4));
    if (await dest.exists()) continue;
    try {
      await entry.rename(dest.path);
      recovered++;
    } catch (_) {}
  }
  return recovered;
}

/// What the Album shows: finished photos and videos. Half-written
/// temporary files, including .filtered.mp4 from older versions, are not.
bool isAlbumFile(String path) {
  final p = path.toLowerCase();
  return p.endsWith('.jpg') || (p.endsWith('.mp4') && !p.endsWith('.filtered.mp4'));
}
