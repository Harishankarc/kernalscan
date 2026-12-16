/// Decides when a code that is already counted may be counted again.
///
/// iOS (Apple Vision via mobile_scanner) delivers a callback only for frames
/// that contain at least one code; frames with nothing in view produce no
/// event. So "the code left" cannot be observed directly. KernalScan instead
/// requires a measured gap: the code must go unseen for [absence] *while the
/// camera is running*. A code held still keeps producing detections every
/// ~150–300 ms, so it is never counted twice no matter how long it stays.
///
/// Time spent paused or stopped (result sheet, another tab, app in the
/// background) never counts as absence: [cameraResumed] restarts the gap.
/// When re-arming is not possible the user adds a unit explicitly with +1.
class PresenceTracker {
  PresenceTracker({this.absence = const Duration(seconds: 2)});

  final Duration absence;
  final Map<String, DateTime> _lastSeen = {};

  /// Call for the code chosen in a frame. Returns true when this is a new
  /// arrival that should add one unit.
  bool arrival(String key, DateTime now) {
    final last = _lastSeen[key];
    _lastSeen[key] = now;
    return last == null || now.difference(last) >= absence;
  }

  /// Call for other codes visible in the same frame. Keeps an already
  /// counted code "present" without counting codes that were never chosen.
  void observe(String key, DateTime now) {
    if (_lastSeen.containsKey(key)) _lastSeen[key] = now;
  }

  /// The camera restarted after a pause. Any absence must be measured again.
  void cameraResumed(DateTime now) {
    for (final k in _lastSeen.keys.toList()) {
      _lastSeen[k] = now;
    }
  }

  bool isTracking(String key) => _lastSeen.containsKey(key);

  void reset() => _lastSeen.clear();
}
