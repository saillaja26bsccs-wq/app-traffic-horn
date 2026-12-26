import '../models/no_honking_zone.dart';

abstract class ZoneRepository {
  Future<List<NoHonkingZone>> listZones();
  Future<void> submitSuggestion(NoHonkingZone zone);
}
