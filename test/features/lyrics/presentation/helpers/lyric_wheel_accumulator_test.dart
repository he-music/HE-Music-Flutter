import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/features/lyrics/presentation/helpers/lyric_wheel_accumulator.dart';

void main() {
  test('accumulates to one line and discards excess after a step', () {
    final wheel = LyricWheelAccumulator();
    expect(wheel.add(40), 0);
    expect(wheel.add(23), 0);
    expect(wheel.add(1), 1);
    expect(wheel.add(192), 1);
    expect(wheel.add(1), 0);
  });

  test('changing direction drops pending movement and reset clears it', () {
    final wheel = LyricWheelAccumulator();
    expect(wheel.add(40), 0);
    expect(wheel.add(0), 0);
    expect(wheel.add(-40), 0);
    expect(wheel.add(-24), -1);
    expect(wheel.add(-40), 0);
    wheel.reset();
    expect(wheel.add(-24), 0);
  });
}
