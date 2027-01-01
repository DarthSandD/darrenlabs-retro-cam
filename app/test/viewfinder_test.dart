import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retrocam/filters.dart';
import 'package:retrocam/main.dart';
import 'package:retrocam/viewfinder_ui.dart';

import 'fake_camera.dart';

void main() {
  late FakePhone phone;
  // The stand-in font of the test tool is twice as wide as real text.
  setUpAll(() async {
    final inter = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      inter.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Inter-$w.otf').readAsBytesSync())));
    }
    await inter.load();
  });
  setUp(() => phone = FakePhone(Directory.systemTemp.createTempSync('camellia')));
  tearDown(() => phone.dir.deleteSync(recursive: true));

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      // Real time as well, for file access.
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 4)));
      await t.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> open(WidgetTester t, {Size size = const Size(384, 823), double text = 1, EdgeInsets padding = const EdgeInsets.only(top: 30, bottom: 16), double? tilt = 2}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.view.padding = FakeViewPadding(top: padding.top, bottom: padding.bottom);
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    phone.install(t);
    await t.pumpWidget(MaterialApp(theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'), home: ViewfinderPage(filter: RetroFilter.classicSLR, testTilt: () => Stream.value(tilt))));
    await settle(t);
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.tap(f);
    await settle(t);
  }

  Finder control(String label) => find.byWidgetPredicate((w) => w is SheetControl && w.label == label);
  SheetControl state(WidgetTester t, String label) => t.widget<SheetControl>(control(label));
  final shutter = find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Shutter');

  group('capture', () {
    // The whole way from the button to the photo engine, for the scene
    // that came out noisy on a phone with v45: dim, and nothing clipped.
    testWidgets('a dim room is averaged from four frames', (t) async {
      phone.scene = {'highlights': 0, 'shadows': 0, 'brightness': 90, 'iso': 800};
      await open(t);
      phone.log.clear();
      await tap(t, shutter);
      expect(phone.log, ['shot', 'stats', 'shot', 'shot', 'shot']);
      expect(phone.developed.single['frames'], hasLength(4));
      expect(phone.developed.single['denoise'], true);
      expect(phone.dir.listSync().where((f) => f.path.contains('CAP')), isEmpty, reason: 'camera files are cleaned up');
    });

    testWidgets('daylight stays one quick shot', (t) async {
      await open(t);
      phone.log.clear();
      await tap(t, shutter);
      expect(phone.log, ['shot', 'stats']);
      expect(phone.developed.single['frames'], hasLength(1));
    });

    testWidgets('exposure always returns to normal, also after a failed frame', (t) async {
      phone.scene = {'highlights': 0.1, 'shadows': 0, 'brightness': 90, 'iso': 200};
      await open(t);
      phone.failAtShot = 4;
      phone.log.clear();
      await tap(t, shutter);
      expect(phone.log, ['shot', 'stats', 'shot', 'shot', 'ev -1.5', 'shot', 'ev 0.0']);
      expect(phone.developed.single['frames'], hasLength(3));
    });

    testWidgets('grain and night reach the photo engine', (t) async {
      await open(t);
      await tap(t, find.byTooltip('Controls'));
      await tap(t, control('GRAIN'));
      await tap(t, control('NIGHT MODE'));
      await tap(t, control('HDR'));
      await t.tapAt(const Offset(190, 90));
      await settle(t);
      await tap(t, shutter);
      expect(phone.developed.single['grain'], 0.0);
      expect(phone.developed.single['tone'], 1.5);
      expect(phone.developed.single['frames'], hasLength(6));
    });
  });

  testWidgets('the small format saves a smaller photo', (t) async {
    await open(t);
    await tap(t, shutter);
    await tap(t, find.text('JPEG'));
    await tap(t, shutter);
    expect(phone.developed.map((d) => d['maxDim']), [4000, 2000]);
  });

  group('automatic flash', () {
    testWidgets('a dim room gets one photo, or the flash would fire four times', (t) async {
      phone.scene = {'highlights': 0, 'shadows': 0, 'brightness': 90, 'iso': 800};
      await open(t);
      await tap(t, find.byTooltip('Flash'));
      phone.log.clear();
      await tap(t, shutter);
      expect(phone.log, ['shot', 'stats']);
    });

    testWidgets('a bright scene still gets its HDR frame', (t) async {
      phone.scene = {'highlights': 0.1, 'shadows': 0, 'brightness': 150, 'iso': 50};
      await open(t);
      await tap(t, find.byTooltip('Flash'));
      await tap(t, shutter);
      expect(phone.developed.single['frames'], hasLength(2));
    });

    testWidgets('Night Mode goes without it and keeps its six frames', (t) async {
      await open(t);
      await tap(t, find.byTooltip('Flash'));
      await tap(t, find.text('NIGHT'));
      expect(phone.log.last, 'flash off');
      await tap(t, shutter);
      expect(phone.developed.single['frames'], hasLength(6));
    });

    testWidgets('videos do not know it', (t) async {
      await open(t);
      await tap(t, find.byTooltip('Flash'));
      await tap(t, find.text('VIDEO'));
      expect(phone.log.last, 'flash off');
      await tap(t, find.byTooltip('Flash'));
      expect(phone.log.last, 'flash torch');
    });
  });

  testWidgets('import is in the Album', (t) async {
    await open(t);
    await tap(t, find.byTooltip('Album'));
    expect(find.byTooltip('Import photo'), findsOneWidget);
  });

  testWidgets('every control does something', (t) async {
    await open(t);
    await tap(t, find.byTooltip('Controls'));
    final flash = <String>[];
    for (var i = 0; i < 3; i++) {
      await tap(t, control('FLASH'));
      flash.add('${state(t, 'FLASH').value}, ${phone.log.last}');
    }
    expect(flash, ['Automatic, flash auto', 'On, flash torch', 'Off, flash off']);

    for (final label in ['HDR', 'GRAIN', 'TIMER', 'NIGHT MODE', 'GRID', 'LEVEL']) {
      final before = state(t, label).active;
      await tap(t, control(label));
      expect(state(t, label).active, !before, reason: label);
    }
    expect(find.byType(GridLines), findsNothing);
    expect(find.byType(LevelLine), findsNothing);
    expect(state(t, 'TIMER').value, '3 seconds');
    await tap(t, control('TIMER'));
    expect(state(t, 'TIMER').value, '10 seconds');

    expect(find.text('12'), findsNWidgets(2), reason: 'in the top row and in the sheet');
    await tap(t, control('FORMAT'));
    expect(find.text('3'), findsNWidgets(3), reason: 'and the 3x zoom stop');

    final ratios = <String>{};
    for (var i = 0; i < 5; i++) {
      ratios.add(state(t, 'ASPECT').value!);
      await tap(t, control('ASPECT'));
    }
    expect(ratios, {'3:4', '4:3', '1:1', '9:16', 'FULL'});

    await tap(t, control('EXPOSURE'));
    expect(find.byType(Slider), findsOneWidget);
    await t.drag(find.byType(Slider), const Offset(60, 0));
    await settle(t);
    await tap(t, find.byTooltip('Close'));
    await tap(t, find.byTooltip('Controls'));
    expect(state(t, 'EXPOSURE').active, true);

    await tap(t, control('STYLES'));
    expect(find.text('PALETTE'), findsOneWidget);
    await tap(t, find.byTooltip('Reset style'));
    await tap(t, find.byTooltip('Controls'));
    expect(state(t, 'EXPOSURE').active, false);

    await tap(t, control('LENSES'));
    expect(find.textContaining('In use:'), findsOneWidget);
    await tap(t, find.text('Restart camera'));
    expect(phone.log.where((l) => l == 'open 0'), hasLength(2));
  });

  testWidgets('controls that videos ignore are off in video mode', (t) async {
    await open(t);
    await tap(t, find.text('VIDEO'));
    expect(find.text('MP4'), findsOneWidget);
    await tap(t, find.byTooltip('Controls'));
    final off = {for (final c in t.widgetList<SheetControl>(find.byType(SheetControl))) if (!c.enabled) c.label};
    expect(off, {'HDR', 'TIMER', 'ASPECT', 'NIGHT MODE', 'FORMAT'});
    await t.tap(control('NIGHT MODE'), warnIfMissed: false);
    await settle(t);
    expect(state(t, 'NIGHT MODE').active, false);
  });

  testWidgets('NIGHT in the mode row is the same Night Mode as everywhere', (t) async {
    await open(t);
    await tap(t, find.text('NIGHT'));
    await tap(t, find.byTooltip('Controls'));
    expect(state(t, 'NIGHT MODE').active, true);
    await tap(t, control('NIGHT MODE'));
    expect(t.widget<ModeSwitch>(find.byType(ModeSwitch)).mode, ShootMode.photo);
    await tap(t, control('NIGHT MODE'));
    await t.tapAt(const Offset(190, 90));
    await settle(t);
    await tap(t, find.text('PHOTO'));
    await tap(t, shutter);
    expect(phone.developed.single['tone'], 1.0);
  });

  testWidgets('cameras are one tap away', (t) async {
    await open(t);
    expect(find.text('Classic SLR'), findsNothing);
    await tap(t, find.byTooltip('Cameras'));
    await tap(t, find.text('Slide 35'));
    await tap(t, shutter);
    expect(phone.developed.single['seed'], RetroFilter.slide35.index + 1);
    await tap(t, find.text('All cameras'));
    expect(find.text('Vintage 135'), findsOneWidget);
    for (final tip in ['Collage', 'What is new', 'Album']) {
      expect(find.byTooltip(tip), findsOneWidget);
    }
  });

  testWidgets('zoom stops and the camera switch reach the camera', (t) async {
    await open(t);
    expect(find.text('.6'), findsOneWidget);
    await tap(t, find.text('2'));
    expect(phone.log.last, 'zoom 2.0');
    expect(find.text('2\u00D7'), findsOneWidget);
    await tap(t, find.byTooltip('Switch camera'));
    expect(phone.log, contains('open 1'));
    await tap(t, find.byTooltip('Switch camera'));
    expect(phone.log.where((l) => l == 'open 0'), hasLength(2));
  });

  testWidgets('back closes the sheet and the panel before the app', (t) async {
    await open(t);
    await tap(t, find.byTooltip('Cameras'));
    await tap(t, find.byTooltip('Controls'));
    final exits = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') exits.add(call.method);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(SheetControl), findsNothing);
    expect(find.text('All cameras'), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('All cameras'), findsNothing);
    expect(exits, isEmpty);
    await t.binding.handlePopRoute();
    expect(exits, hasLength(1));
  });

  testWidgets('the sheet follows a finger down', (t) async {
    await open(t);
    await tap(t, find.byTooltip('Controls'));
    await t.drag(control('GRID'), const Offset(0, 260));
    await settle(t);
    expect(find.byType(SheetControl), findsNothing);
  });

  testWidgets('the tilt sensor only runs while the level is in view', (t) async {
    var listeners = 0;
    final source = StreamController<double?>.broadcast(onListen: () => listeners++, onCancel: () => listeners--);
    Widget level(bool ticking) => MaterialApp(home: TickerMode(enabled: ticking, child: LevelLine(source: () => source.stream)));
    await t.pumpWidget(level(true));
    expect(listeners, 1);
    await t.pumpWidget(level(false));
    expect(listeners, 0);
    await t.pumpWidget(level(true));
    expect(listeners, 1);
    await t.pumpWidget(const SizedBox());
    expect(listeners, 0);
  });

  // An overflow throws in a test, so drawing every state is the check.
  for (final (name, size, text, padding) in const [
    ('a tall phone', Size(384, 823), 1.0, EdgeInsets.only(top: 30, bottom: 16)),
    ('a small phone with a button bar', Size(360, 640), 1.0, EdgeInsets.only(top: 24, bottom: 48)),
    ('a very small phone', Size(320, 568), 1.0, EdgeInsets.only(top: 20)),
    ('large text', Size(360, 780), 1.6, EdgeInsets.only(top: 30, bottom: 16)),
    ('a tablet', Size(800, 1200), 1.0, EdgeInsets.only(top: 24, bottom: 24)),
  ]) {
    testWidgets('everything fits on $name', (t) async {
      await open(t, size: size, text: text, padding: padding);
      await tap(t, find.byTooltip('Cameras'));
      await tap(t, find.byTooltip('Cameras'));
      await tap(t, find.byTooltip('Controls'));
      for (final label in ['TIMER', 'ASPECT', 'ASPECT', 'ASPECT', 'ASPECT', 'EXPOSURE']) {
        await t.ensureVisible(control(label));
        await tap(t, control(label));
      }
      await tap(t, find.byTooltip('Controls'));
      await t.ensureVisible(control('STYLES'));
      await tap(t, control('STYLES'));
      await tap(t, find.text('VIDEO'));
    });
  }
}
