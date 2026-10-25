import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retrocam/camera_icons.dart';
import 'package:retrocam/filters.dart';

void main() {
  testWidgets('new camera icon builds for every filter', (WidgetTester tester) async {
    for (final filter in RetroFilter.values) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: newCameraIcon(filter, 32)))));
      await tester.pump();
      expect(find.byType(SizedBox), findsWidgets);
    }
    expect(RetroFilter.values.length, 39);
  });
}
