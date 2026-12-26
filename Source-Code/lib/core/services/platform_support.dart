import 'package:flutter/foundation.dart';

/// Single home for platform capability checks.
///
/// Native plugins (microphone, GPS, SQLite) are unavailable in Chrome preview;
/// conditional imports provide read-only stubs there instead.
abstract final class PlatformSupport {
  static bool get isWeb => kIsWeb;
  static bool get hasNativeSensors => !kIsWeb;
}
