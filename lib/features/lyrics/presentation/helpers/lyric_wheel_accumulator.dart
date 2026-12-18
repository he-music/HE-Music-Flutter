/// Converts desktop scroll deltas into at most one lyric line step per event.
class LyricWheelAccumulator {
  static const _step = 64.0;

  double _delta = 0;
  int _direction = 0;

  int add(double delta) {
    final direction = delta == 0 ? 0 : (delta > 0 ? 1 : -1);
    if (direction != 0 && _direction != 0 && direction != _direction) {
      _delta = 0;
    }
    if (direction != 0) _direction = direction;
    _delta += delta;
    final step = (_delta / _step).truncate().clamp(-1, 1);
    if (step != 0) _delta = 0;
    return step;
  }

  void reset() {
    _delta = 0;
    _direction = 0;
  }
}
