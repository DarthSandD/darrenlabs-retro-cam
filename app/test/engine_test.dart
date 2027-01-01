import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:retrocam/camera_engine.dart';
import 'package:retrocam/filters.dart';
import 'package:retrocam/main.dart';

Uint8List jpg(int w, int h, void Function(img.Image) paint) {
  final image = img.Image(width: w, height: h, numChannels: 3);
  paint(image);
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('zoom', () {
    test('ultra-wide is offered when the phone reports 0.6x', () {
      expect(zoomPresets(0.6, 10), [0.6, 1.0, 2.0, 3.0, 5.0, 10.0]);
      expect(zoomPresets(1, 1), [1.0]);
      expect(zoomPresets(1, 4), [1.0, 2.0, 3.0]);
    });

    test('a burst of values runs the first and the last only', () async {
      final seen = <double>[];
      final gate = Completer<void>();
      final zoom = LatestOnly<double>((v) async {
        seen.add(v);
        if (v == 1) await gate.future;
        if (v == 4) throw StateError('camera closed');
      });
      final done = zoom.push(1);
      zoom.push(2);
      zoom.push(3);
      zoom.push(4);
      gate.complete();
      await done;
      await zoom.push(5);
      expect(seen, [1, 4, 5]);
    });
  });

  group('capture plan', () {
    List<double> plan(SceneStats? scene, {bool hdr = true, bool night = false, double range = 2}) =>
        extraFrames(scene, hdr: hdr, night: night, minEv: -range, maxEv: range);

    // The phone photo that v45 failed on: brightness 90 of 255, nothing
    // blown out, nothing crushed. v45 planned no extra frames for it.
    test('a dim room gets several frames, even with nothing clipped', () {
      expect(plan(const SceneStats(highlights: 0, shadows: 0, brightness: 90)), [0, 0, 0]);
      expect(plan(const SceneStats(highlights: 0, shadows: 0, brightness: 90, iso: 800)), [0, 0, 0]);
      expect(plan(const SceneStats(highlights: 0, shadows: 0, brightness: 140, iso: 200)), [0, 0]);
    });
    test('a dark subject in daylight is not mistaken for a dim room', () {
      expect(plan(const SceneStats(highlights: 0, shadows: 0.02, brightness: 60, iso: 50)), isEmpty);
    });
    test('daylight takes extra frames only for the end that is clipped', () {
      expect(plan(const SceneStats(highlights: 0.001, shadows: 0.02, brightness: 130, iso: 50)), isEmpty);
      expect(plan(const SceneStats(highlights: 0.05, shadows: 0.02, brightness: 130, iso: 50)), [-1.5]);
      expect(plan(const SceneStats(highlights: 0, shadows: 0.3, brightness: 130, iso: 50)), [1.5]);
    });
    test('a lamp in a dim room gets both, but never a longer exposure', () {
      expect(plan(const SceneStats(highlights: 0.02, shadows: 0.3, brightness: 80, iso: 1000)), [0, 0, 0, -1.5]);
    });
    test('night averages six frames, also with HDR off', () {
      const scene = SceneStats(highlights: 0.02, shadows: 0.3, brightness: 40, iso: 2000);
      expect(plan(scene, hdr: false, night: true), [0, 0, 0, 0, 0]);
      expect(plan(scene, night: true), [0, 0, 0, 0, 0, -1.5]);
    });
    test('without stats, and within the range of the phone', () {
      expect(plan(null, range: 1), [0, 0, -1]);
      expect(plan(null, range: 0), [0, 0]);
      expect(plan(null, hdr: false), isEmpty);
    });
  });

  test('zoom chips light up at the last stop reached', () {
    const presets = [0.6, 1.0, 2.0, 5.0];
    expect([0.6, 0.9, 1.0, 2.4, 9.0].map((z) => activeZoomPreset(presets, z)), [0, 0, 1, 2, 3]);
    expect(zoomLabel(0.6), '.6');
    expect(zoomLabel(2, active: true), '2\u00D7');
    expect(zoomLabel(2.44, active: true), '2.4\u00D7');
  });

  test('level works upright and on both sides', () {
    expect(offLevel(3), 3);
    expect(offLevel(-88), 2);
    expect(offLevel(91.5), 1.5);
    expect(offLevel(179), -1);
  });

  test('a failed job does not stop the queue', () async {
    final queue = SerialQueue();
    final order = <int>[];
    final first = queue.add<void>(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      order.add(1);
      throw StateError('first');
    });
    final second = queue.add(() async => order.add(2));
    await expectLater(first, throwsStateError);
    await second;
    expect(order, [1, 2]);
  });

  group('native channel', () {
    const channel = MethodChannel('com.darrenlabs.retrocam/native');
    void answer(Future<Object?>? Function(MethodCall)? handler) =>
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, handler);
    tearDown(() => answer(null));

    test('out of memory on the native side falls back instead of failing', () async {
      answer((_) async => throw PlatformException(code: 'DEVELOP_FAILED', message: 'java.lang.OutOfMemoryError'));
      expect(await nativeDevelop(['/a.jpg'], '/nowhere/out.jpg', const PhotoSettings(filter: RetroFilter.ccd2000)), isFalse);
      expect(await nativeSceneStats('/a.jpg'), isNull);
      expect(await nativeDeviceTurns(), 0);
    });

    test('the request carries the frozen settings', () async {
      MethodCall? seen;
      answer((call) async {
        seen = call;
        return 1;
      });
      final dir = await Directory.systemTemp.createTemp('camellia');
      addTearDown(() => dir.delete(recursive: true));
      final out = File('${dir.path}/out.jpg')..writeAsBytesSync([1]);
      const settings = PhotoSettings(filter: RetroFilter.instantMini, aspect: 0.75, quarterTurns: 1, night: true, lut: 0.5, grain: false);
      expect(await nativeDevelop(['/a.jpg', '/b.jpg'], out.path, settings), isTrue);
      final args = seen!.arguments as Map;
      expect(args['frames'], ['/a.jpg', '/b.jpg']);
      expect(args['matrix'], hasLength(20));
      expect(args['frame'], 'instant');
      expect(args['tone'], 1.5);
      expect(args['grain'], 0.0);
      expect(args['denoise'], true);
      expect(args['turns'], 1);
      expect(args['lut'], 0.5);
    });
  });

  group('files', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('camellia'));
    tearDown(() => dir.delete(recursive: true));

    test('a failed write keeps the old photo', () async {
      final dest = File('${dir.path}/retro_1.jpg')..writeAsStringSync('old');
      // A folder in the way of the temporary file makes the write fail.
      await Directory('${dest.path}.tmp').create();
      await expectLater(writeFileAtomically(dest, Uint8List(3)), throwsA(isA<FileSystemException>()));
      expect(dest.readAsStringSync(), 'old');
    });

    test('a video deleted while its filter ran stays deleted', () async {
      final dest = File('${dir.path}/video_1.mp4');
      final filtered = File('${dir.path}/video_1.mp4.tmp')..writeAsStringSync('new');
      expect(await atomicReplaceVideo(dest, filtered), isFalse);
      expect(dest.existsSync(), isFalse);
      expect(filtered.existsSync(), isFalse);
    });

    test('a recording stranded by an older version comes back', () async {
      File('${dir.path}/video_1.mp4.bak').writeAsStringSync('lost');
      File('${dir.path}/video_2.mp4').writeAsStringSync('filtered');
      File('${dir.path}/video_2.mp4.bak').writeAsStringSync('raw');
      expect(await recoverStrandedVideos(dir), 1);
      expect(File('${dir.path}/video_1.mp4').readAsStringSync(), 'lost');
      expect(File('${dir.path}/video_2.mp4').readAsStringSync(), 'filtered');
    });

    test('the Album ignores unfinished files', () {
      expect(isAlbumFile('/x/retro_1.jpg'), isTrue);
      expect(isAlbumFile('/x/video_1.mp4'), isTrue);
      for (final p in ['/x/retro_1.jpg.tmp', '/x/video_1.mp4.tmp', '/x/video_1.mp4.bak', '/x/video_1.mp4.filtered.mp4', '/x/favorites.json']) {
        expect(isAlbumFile(p), isFalse, reason: p);
      }
    });
  });

  test('an import the filter pipeline cannot read is converted first', () async {
    // BMP stands in for HEIC, which this machine cannot decode: neither
    // is recognised by its header, and both go through the engine codec.
    final bmp = img.encodeBmp(img.Image(width: 40, height: 20, numChannels: 3)..clear(img.ColorRgb8(10, 200, 30)));
    final out = await capImageBytes(Uint8List.fromList(bmp));
    expect(out.sublist(0, 2), [0xFF, 0xD8]);
    final decoded = img.decodeJpg(out)!;
    expect((decoded.width, decoded.height), (40, 20));
    expect(decoded.getPixel(20, 10).g, greaterThan(180));
  });

  test('fisheye at half LUT is one picture, not two', () {
    // A dark line off centre. Warped once it stays one line.
    final bytes = jpg(200, 200, (i) {
      i.clear(img.ColorRgb8(220, 220, 220));
      img.fillRect(i, x1: 150, y1: 0, x2: 153, y2: 199, color: img.ColorRgb8(0, 0, 0));
    });
    final out = img.decodeJpg(processPhotoBytes(bytes, RetroFilter.sharpCompact, fisheye: true, lutIntensity: 0.5, grainEnabled: false))!;
    var lines = 0;
    for (var x = 101; x < 199; x++) {
      if (out.getPixel(x, 100).r < 150 && out.getPixel(x - 1, 100).r >= 150) lines++;
    }
    expect(lines, 1);
  });

  test('the date stamp grows with the photo', () {
    int stampHeight(int w, int h) {
      final bytes = jpg(w, h, (i) => i.clear(img.ColorRgb8(20, 20, 20)));
      final out = img.decodeJpg(processPhotoBytes(bytes, RetroFilter.sharpCompact, dateStamp: true, dateText: '2027.01.01', grainEnabled: false))!;
      var first = -1, last = -1;
      for (final p in out) {
        if (p.r > 150 && p.b < 120) {
          if (first < 0) first = p.y;
          last = p.y;
        }
      }
      return last - first + 1;
    }

    final preview = stampHeight(720, 960) / 960;
    final saved = stampHeight(2160, 2880) / 2880;
    expect(saved, closeTo(preview, 0.004));
  });

  test('collage crops instead of stretching', () {
    void circle(img.Image i) {
      i.clear(img.ColorRgb8(255, 255, 255));
      img.fillCircle(i, x: i.width ~/ 2, y: i.height ~/ 2, radius: 60, color: img.ColorRgb8(0, 0, 0));
    }

    final out = img.decodeJpg(makeCollage([jpg(300, 400, circle), jpg(400, 300, circle)]))!;
    // Second cell: the circle must be as wide as it is tall.
    final cx = 300 + 6 + 150;
    var wide = 0, tall = 0;
    for (var x = 306; x < 606; x++) {
      if (out.getPixel(x, 150).r < 128) wide++;
    }
    for (var y = 0; y < 300; y++) {
      if (out.getPixel(cx, y).r < 128) tall++;
    }
    expect((wide - tall).abs(), lessThanOrEqualTo(2));
  });

  test('a collage of many large photos stays bounded', () {
    final photo = jpg(3000, 4000, (i) => i.clear(img.ColorRgb8(90, 90, 90)));
    final out = img.decodeJpg(makeCollage(List.filled(8, photo)))!;
    expect(out.width * out.height, lessThan(25000000));
  });

  test('live preview matrix and processed photo agree', () async {
    // Guards the one set of numbers that viewfinder, native engine, and
    // video all read.
    final src = img.Image(width: 61, height: 61, numChannels: 4)..clear(img.ColorRgba8(150, 110, 70, 255));
    for (final f in RetroFilter.values) {
      if (f == RetroFilter.vhsLook) continue;
      final centre = processBase(src, f, grainEnabled: false).getPixel(30, 30);
      final m = livePreviewMatrix(f);
      final r = (m[0] * 150 + m[1] * 110 + m[2] * 70 + m[4]).clamp(0, 255);
      expect(centre.r, closeTo(r, 3), reason: f.name);
    }
  });
}
