import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';

/// Shared, low-overhead basemap tile configuration for modest Android devices.
///
/// - `keepBuffer: 1` / `panBuffer: 0` limit the number of off-screen tiles kept
///   in memory and requested ahead of the visible viewport.
/// - `TileDisplay.instantaneous()` avoids a per-tile fade animation controller
///   and repaint during tile loading.
/// - `EvictErrorTileStrategy.dispose` releases failed tile images instead of
///   retaining them in Flutter's image cache.
/// - The [TileLayer] instance is held stable by the calling map card across
///   marker/selection rebuilds, so `flutter_map` does not recreate its tile
///   provider or re-request visible tiles for UI-only state changes.
abstract final class HonkLessTileLayer {
  static TileLayer build({
    required String urlTemplate,
    required int retryVersion,
    required ValueChanged<Object>? onError,
  }) =>
      TileLayer(
        key: ValueKey<int>(retryVersion),
        urlTemplate: urlTemplate,
        userAgentPackageName: 'com.honkless.app',
        keepBuffer: 1,
        panBuffer: 0,
        tileDisplay: const TileDisplay.instantaneous(),
        evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
        errorTileCallback: (tile, error, stackTrace) => onError?.call(error),
      );
}
