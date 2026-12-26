import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/map/honkless_tile_layer.dart';

void main() {
  test('uses low-memory tile settings and installs an error callback', () {
    final layer = HonkLessTileLayer.build(
      urlTemplate: 'https://example.invalid/{z}/{x}/{y}.png',
      retryVersion: 3,
      onError: (_) {},
    );

    expect(layer.keepBuffer, 1);
    expect(layer.panBuffer, 0);
    expect(layer.tileDisplay, const TileDisplay.instantaneous());
    expect(layer.evictErrorTileStrategy, EvictErrorTileStrategy.dispose);
    expect(layer.key, const ValueKey<int>(3));
    expect(layer.errorTileCallback, isNotNull);
    expect(forwarded, isNull);
  });
}
