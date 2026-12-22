import 'package:flutter_test/flutter_test.dart';
import 'package:snapmap/models/snapmap_models.dart';

void main() {
  test('Distance calculation and formatting work accurately', () {
    final meters = calculateDistanceMeters(31.9539, 35.9106, 31.9502, 35.9254);
    expect(meters, greaterThan(1000));
    expect(formatDistance(450), '450 m away');
    expect(formatDistance(2400), '2.4 km away');
  });
}
