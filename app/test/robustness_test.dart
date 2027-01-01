import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:retrocam/camera_engine.dart';
import 'package:retrocam/main.dart';

void main() {
  test('modifiedMillis returns 0 for a missing file instead of throwing', () {
    expect(modifiedMillis(File('/nonexistent/retro_1.jpg')), 0);
  });

  test('modifiedMillis returns a real timestamp for an existing file', () async {
    final dir = await Directory.systemTemp.createTemp('camellia-robust');
    try {
      final file = File('${dir.path}/retro_1.jpg');
      await file.writeAsBytes([1, 2, 3]);
      expect(modifiedMillis(file), greaterThan(0));
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('atomicReplaceVideo swaps in the filtered file on success', () async {
    final dir = await Directory.systemTemp.createTemp('camellia-robust');
    try {
      final dest = File('${dir.path}/video_1.mp4');
      final filtered = File('${dir.path}/video_1.mp4.filtered.mp4');
      await dest.writeAsString('orig');
      await filtered.writeAsString('new');
      expect(await atomicReplaceVideo(dest, filtered), isTrue);
      expect(await dest.readAsString(), 'new');
      expect(await filtered.exists(), isFalse);
      expect(await File('${dest.path}.bak').exists(), isFalse);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('atomicReplaceVideo keeps the original when the filtered file is missing', () async {
    final dir = await Directory.systemTemp.createTemp('camellia-robust');
    try {
      final dest = File('${dir.path}/video_1.mp4');
      final filtered = File('${dir.path}/video_1.mp4.filtered.mp4');
      await dest.writeAsString('orig');
      expect(await atomicReplaceVideo(dest, filtered), isFalse);
      expect(await dest.readAsString(), 'orig');
      expect(await File('${dest.path}.bak').exists(), isFalse);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
