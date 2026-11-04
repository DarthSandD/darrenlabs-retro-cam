import 'package:flutter_test/flutter_test.dart';
import 'package:retrocam/main.dart';

void main() {
  test('lens names map zoom to the lens a user would pick', () {
    expect(lensNameForZoom(0.5), 'Ultra-wide');
    expect(lensNameForZoom(1.0), 'Wide');
    expect(lensNameForZoom(2.0), 'Tele');
    expect(lensNameForZoom(3.0), 'Tele');
    expect(lensNameForZoom(5.0), 'Super tele');
    expect(lensNameForZoom(10.0), 'Super tele');
  });
}
