import '../../../core/models/record_origin.dart';
import '../../../core/services/seed_asset_loader.dart';
import '../domain/models/no_honking_zone.dart';
import '../domain/repositories/zone_repository.dart';
import 'demo_zone_content.dart';

/// Loads demonstration zone entries from `assets/data/seed_data.json` tagged
/// [RecordOrigin.sample] and normalizes every entry through
/// [ZoneDemoContent.demonstrationFrom] so no official restriction is invented.
///
/// Locally submitted suggestions are kept in [ZoneStatus.pending] tagged
/// [RecordOrigin.userGenerated] with an explicit non-authoritative source and
/// are never auto-verified. Verified official records require an authoritative
/// feed not present in the MVP.
class SeedZoneRepository implements ZoneRepository {
  SeedZoneRepository(this._seedLoader);

  final SeedAssetLoader _seedLoader;
  final List<NoHonkingZone> _suggestions = <NoHonkingZone>[];

  @override
  Future<List<NoHonkingZone>> listZones() async {
    final seed = await _seedLoader.load();
    final raw = seed['zones'];
    if (raw == null) return List<NoHonkingZone>.unmodifiable(_suggestions);
    if (raw is! List) {
      throw const FormatException('Bundled "zones" entry is not a list');
    }
    final zones = <NoHonkingZone>[..._suggestions];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map) {
        throw FormatException('Bundled zones[$i] is not an object');
      }
      final row = <String, Object?>{
        for (final entry in item.entries)
          entry.key.toString(): entry.value as Object?,
      };
      zones.add(ZoneDemoContent.demonstrationFrom(row));
    }
    return List<NoHonkingZone>.unmodifiable(zones);
  }

  @override
  Future<void> submitSuggestion(NoHonkingZone zone) async {
    // Verification requires a backend/admin feed not present in the MVP.
    _suggestions.add(
      zone.copyWith(
        origin: RecordOrigin.userGenerated,
        status: ZoneStatus.pending,
        source: ZoneDemoContent.suggestionSource,
        verifier: null,
        verifiedAt: null,
        effectiveHours: null,
      ),
    );
  }
}
