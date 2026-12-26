import '../domain/models/privacy_models.dart';

class InMemoryConsentRepository implements ConsentRepository {
  PrivacyConsent _consent = const PrivacyConsent();

  @override
  Future<PrivacyConsent> load() async => _consent;

  @override
  Future<void> save(PrivacyConsent consent) async {
    _consent = consent;
  }
}
