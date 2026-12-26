import 'web_noise_meter_service.dart'
    if (dart.library.io) 'noise_meter_service_impl.dart' as impl;

import '../domain/services/monitoring_services.dart';

/// Selects the native plugin adapter or the web preview stub.
NoiseMeterService createNoiseMeterService() => impl.createNoiseMeterService();
