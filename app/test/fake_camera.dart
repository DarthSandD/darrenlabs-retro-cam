import 'dart:async';
import 'dart:io';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A phone for viewfinder tests: two cameras, a photo engine that writes
/// down what it was asked to do, and a folder for the files.
class FakePhone extends CameraPlatform {
  FakePhone(this.dir, {this.picture = const ColoredBox(color: Color(0xFF8A7A6A))});
  final Directory dir;
  final Widget picture;

  /// What the photo engine says about the first frame.
  Map<String, double> scene = {'highlights': 0, 'shadows': 0, 'brightness': 128, 'iso': 50};

  /// Everything the app asked the camera to do, in order.
  final List<String> log = [];
  final List<Map<Object?, Object?>> developed = [];
  int? failAtShot;
  int _shots = 0;
  int _ids = 0;
  final Map<int, StreamController<CameraEvent>> _events = {};

  void install(WidgetTester tester) {
    CameraPlatform.instance = this;
    final messenger = tester.binding.defaultBinaryMessenger;
    void channel(String name, Object? Function(MethodCall) answer) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async => answer(call));
      addTearDown(() => messenger.setMockMethodCallHandler(MethodChannel(name), null));
    }

    channel('plugins.flutter.io/path_provider', (_) => dir.path);
    channel('flutter.baseflow.com/permissions/methods', (call) => call.method == 'requestPermissions' ? {for (final p in call.arguments as List) p: 1} : 1);
    channel('flutter_display_mode', (_) => null);
    channel('gal', (_) => true);
    channel('com.darrenlabs.retrocam/native', (call) {
      switch (call.method) {
        case 'exposureStats':
          log.add('stats');
          return scene;
        case 'deviceTurns':
          return 0;
        case 'developPhoto':
          final args = call.arguments as Map<Object?, Object?>;
          developed.add(args);
          File(args['out']! as String).writeAsBytesSync(const [1, 2, 3]);
          return (args['frames']! as List).length;
      }
      return null;
    });
  }

  @override
  Future<List<CameraDescription>> availableCameras() async => const [
        CameraDescription(name: '0', lensDirection: CameraLensDirection.back, sensorOrientation: 90),
        CameraDescription(name: '1', lensDirection: CameraLensDirection.front, sensorOrientation: 270),
      ];

  @override
  Future<int> createCameraWithSettings(CameraDescription cameraDescription, MediaSettings mediaSettings) async {
    log.add('open ${cameraDescription.name}');
    _events[_ids] = StreamController<CameraEvent>.broadcast();
    return _ids++;
  }

  @override
  Future<void> initializeCamera(int cameraId, {ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown}) async {
    _events[cameraId]!.add(CameraInitializedEvent(cameraId, 1600, 1200, ExposureMode.auto, true, FocusMode.auto, true));
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) => _events[cameraId]!.stream.where((e) => e is CameraInitializedEvent).cast();
  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) => StreamController<CameraErrorEvent>.broadcast().stream;
  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() => const Stream.empty();
  @override
  Future<double> getMinZoomLevel(int cameraId) async => 0.6;
  @override
  Future<double> getMaxZoomLevel(int cameraId) async => 8;
  @override
  Future<double> getMinExposureOffset(int cameraId) async => -2;
  @override
  Future<double> getMaxExposureOffset(int cameraId) async => 2;
  @override
  Future<double> getExposureOffsetStepSize(int cameraId) async => 0.1;
  @override
  Future<double> setExposureOffset(int cameraId, double offset) async {
    log.add('ev $offset');
    return offset;
  }

  @override
  Future<void> setFlashMode(int cameraId, FlashMode mode) async => log.add('flash ${mode.name}');
  @override
  Future<void> setZoomLevel(int cameraId, double zoom) async => log.add('zoom $zoom');
  @override
  Future<XFile> takePicture(int cameraId) async {
    log.add('shot');
    if (++_shots == failAtShot) throw PlatformException(code: 'captureTimeout');
    return XFile((File('${dir.path}/CAP$_shots.jpg')..writeAsBytesSync(const [0])).path);
  }

  @override
  Widget buildPreview(int cameraId) => picture;
  @override
  Future<void> dispose(int cameraId) async {}
}
