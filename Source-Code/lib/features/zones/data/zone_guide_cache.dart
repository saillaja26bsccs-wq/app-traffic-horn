import '../../../core/models/model_validation.dart';
import '../../../core/services/offline_cache.dart';
import '../../../core/utils/utc_time_format.dart';
import '../domain/models/no_honking_zone.dart';

/// A previously loaded no-honking zone guide stored on this device with its
/// UTC last-updated time.
class CachedZoneGuide {
  CachedZoneGuide({
    required this.zones,
    required this.cachedAt,
  }) {
    ModelValidation.timestamp(cachedAt, 'cachedAt');
  }

  factory CachedZoneGuide.fromMap(
    Map<String, Object?> map, {
    DateTime? cachedAt,
  }) {
    final raw = map['zones'];
    if (raw is! List) {
      throw const FormatException('zones must be a list');
    }
    return CachedZoneGuide(
      zones: <NoHonkingZone>[
        for (final item in raw)
          NoHonkingZone.fromMap(ModelValidation.map(item, 'zones[]')),
      ],
      cachedAt: cachedAt ?? ModelValidation.timestamp(map['cachedAt'], 'cachedAt'),
    );
  }

  final List<NoHonkingZone> zones;
  final DateTime cachedAt;

  String get lastUpdatedLabel => UtcTimeFormat.label(cachedAt);

  Map<String, Object?> toMap() => <String, Object?>{
        'cachedAt': cachedAt.toUtc().toIso8601String(),
        'zones': <Object?>[for (final zone in zones) zone.toMap()],
      };
}

/// Local-only cache for the last successfully loaded zone guide.
///
/// Used solely as an explicitly labelled fallback when the zone source cannot
/// be loaded. The cache retains the original zone source, status and demo
/// attribution; it never invents or upgrades official restrictions.
class ZoneGuideCache {
  const ZoneGuideCache(this._cache);

  static const String key = 'zone_guide:bundled';

  final OfflineCache _cache;

  Future<CachedZoneGuide?> read() async {
    final snapshot = await _cache.read(key);
    if (snapshot == null) return null;
    return CachedZoneGuide.fromMap(
      snapshot.payload,
      cachedAt: snapshot.cachedAt,
    );
  }

  Future<void> write(List<NoHonkingZone> zones, {DateTime? cachedAt}) async {
    final guide = CachedZoneGuide(
      zones: zones,
      cachedAt: (cachedAt ?? DateTime.now()).toUtc(),
    );
    await _cache.write(key, guide.toMap());
  }
}
