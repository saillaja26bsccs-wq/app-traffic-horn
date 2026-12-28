import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/noise_thresholds.dart';
import '../../../../core/permissions/permission_service.dart';
import '../../../location/data/default_area_cell_mapper.dart';
import '../../../location/domain/repositories/location_repository.dart';
import '../../../location/domain/services/location_tagging_service.dart';
import '../../data/heuristic_horn_detector.dart';
import '../../data/noise_meter_factory.dart';
import '../../domain/models/noise_session.dart';
import '../../domain/models/relative_noise_estimate.dart';
import '../../domain/repositories/noise_session_repository.dart';
import '../../domain/services/monitoring_services.dart';

/// Lifecycle of an active measurement session.
enum MonitoringStatus { idle, running, paused }

/// Owns the single active measurement session: start, pause, resume, stop,
/// real UTC timestamps, active duration, derived relative levels, a bounded
/// trend, interruption handling and idempotent session persistence.
///
/// Only numeric [RelativeNoiseEstimate] values enter this controller — raw
/// audio never leaves the platform adapter. Coarse ~2.2 km area context is
/// optional, disabled by default, and resolved with a single permissions-aware
/// lookup only after a completed session with at least one numeric sample.
///
/// Guarantees:
/// - At most one session can be in flight; overlapping start/stop/interruption
///   calls share the same in-flight operation, so no duplicate session is saved.
/// - The microphone plugin is stopped before any finalization completes, so
///   capture is inactive once a session ends (user stop, pause, navigation,
///   backgrounding, permission revocation, stream error or stall).
class MonitoringController extends ChangeNotifier {
  MonitoringController({
    NoiseMeterService? meter,
    HornDetector? hornDetector,
    NoiseSessionRepository? sessionRepository,
    LocationRepository? locationRepository,
    AreaCellMapper? areaCellMapper,
    PermissionService? permissions,
    LocationTaggingService? locationTagger,
    DateTime Function()? clock,
    Duration? streamStallTimeout,
    ValueChanged<NoiseSession>? onSessionSaved,
  })  : _meter = meter ?? createNoiseMeterService(),
        _ownsMeter = meter == null,
        _onSessionSaved = onSessionSaved,
        _detector = hornDetector ?? HeuristicHornDetector(),
        _sessionRepository = sessionRepository,
        _locationTagger = locationTagger ??
            (locationRepository == null
                ? null
                : LocationTaggingService(
                    permissions: permissions ?? const PermissionService(),
                    repository: locationRepository,
                    mapper: areaCellMapper ?? const DefaultAreaCellMapper(),
                  )),
        _clock = clock ?? (() => DateTime.now().toUtc()),
        streamStallTimeout =
            streamStallTimeout ?? NoiseThresholds.streamStallTimeout;

  /// Maximum number of recent dB samples retained for the trend chart.
  static const int maxTrendSamples = 60;

  final NoiseMeterService _meter;
  final bool _ownsMeter;
  final HornDetector _detector;
  final NoiseSessionRepository? _sessionRepository;
  final LocationTaggingService? _locationTagger;
  final DateTime Function() _clock;
  final Uuid _uuid = const Uuid();
  final Duration streamStallTimeout;
  final ValueChanged<NoiseSession>? _onSessionSaved;

  StreamSubscription<RelativeNoiseEstimate>? _readingSub;
  Timer? _timer;
  Timer? _watchdog;

  // Single-flight guards: concurrent/interrupting calls share one operation.
  Future<MicrophoneAccessResult>? _startInFlight;
  Future<MicrophoneAccessResult>? _resumeInFlight;
  Future<void>? _pauseInFlight;
  Future<void>? _stopInFlight;
  Future<void>? _meterStopInFlight;

  /// Incremented for every new session and every finalization, invalidating
  /// late permission and reading callbacks.
  int _sessionGeneration = 0;
  int _finalizedGeneration = -1;

  MonitoringStatus status = MonitoringStatus.idle;
  double currentDb = 0;
  double averageDb = 0;
  double peakDb = 0;
  int hornCount = 0;
  int sampleCount = 0;
  Duration elapsed = Duration.zero;
  Duration _pausedDuration = Duration.zero;
  int _pauseCount = 0;
  DateTime? startedAt;

  /// The last saved numeric session summary (never illustrative).
  NoiseSession? lastSession;

  /// Why the last session ended, and a user-facing notice when an interruption
  /// cut it short (null for a normal user-initiated stop).
  SessionEndReason? lastEndReason;
  String? interruptionNotice;

  /// Signal-quality indicator for the latest relative estimate (never an
  /// accuracy certification).
  MeasurementConfidence? confidence;

  /// Active interpretation caveats for the latest relative estimate.
  Set<MeasurementLimitation> limitations = <MeasurementLimitation>{};

  /// Whether a completed session may attempt one-shot coarse-area tagging.
  /// Off by default; enabled only after the user opts in via "Enable location"
  /// and the OS reports granted location permission.
  bool locationTaggingEnabled = false;

  /// Outcome of the last completed-session coarse-area lookup.
  LocationTaggingOutcome? lastLocationTaggingOutcome;
  /// Actionable explanation of the last optional coarse-area lookup.
  String? locationTaggingNotice;

  final List<double> _trend = [];

  /// Recent dB estimates, oldest first. Bounded to [maxTrendSamples].
  List<double> get trend => List<double>.unmodifiable(_trend);

  /// Backwards-compatible alias for the running state.
  bool get isMonitoring => status == MonitoringStatus.running;
  bool get isPaused => status == MonitoringStatus.paused;
  bool get isActive => status != MonitoringStatus.idle;

  /// True only while the microphone plugin stream is subscribed. False on
  /// pause, stop, navigation, backgrounding and after an interruption.
  bool get isMicrophoneActive => _meterRunning;

  /// Exact error detail reported by the microphone adapter when starting or
  /// capturing fails (e.g. HTTPS required, permission denied, mic in use).
  String? get lastMicrophoneError {
    final Object meter = _meter;
    return meter is NoiseMeterErrorReporter ? meter.lastErrorMessage : null;
  }

  /// True only while the explicit post-stop coarse-area lookup is running.
  bool get isLocationTaggingInFlight => _locationTaggingInFlight;

  /// Cancels any in-flight coarse-area lookup and discards its late result.
  /// Called on navigation, backgrounding and explicit user opt-out so no
  /// location processing silently continues after monitoring stops.
  void cancelLocationTagging({bool showNotice = false}) {
    _locationTaggingGeneration++;
    if (!_locationTaggingInFlight) return;
    _locationTaggingInFlight = false;
    _areaCellId = null;
    lastLocationTaggingOutcome = null;
    locationTaggingNotice = showNotice
        ? 'Broad area tagging was cancelled. No location was read or saved.'
        : null;
    notifyListeners();
  }

  /// Total paused time within the current or last session.
  Duration get pausedDuration => _pausedDuration;
  int get pauseCount => _pauseCount;

  double _dbSum = 0;
  String? _areaCellId;
  bool _meterRunning = false;
  bool _locationTaggingInFlight = false;
  int _locationTaggingGeneration = 0;
  DateTime? _lastActiveSampleAt;
  DateTime? _pausedAt;
  DateTime? _lastReadingNotifyAt;

  /// True while the meter, its timer/watchdog, a completed-session coarse-area
  /// lookup, or an in-flight start/pause/resume/stop operation remains active.
  bool get hasActiveTasks =>
      isActive ||
      _meterRunning ||
      _locationTaggingInFlight ||
      _timer != null ||
      _watchdog != null ||
      _readingSub != null ||
      _startInFlight != null ||
      _resumeInFlight != null ||
      _pauseInFlight != null ||
      _stopInFlight != null ||
      _meterStopInFlight != null;

  /// Enables or disables optional coarse-area tagging of completed sessions.
  /// Never requests OS permission here; the UI requests it only on an explicit
  /// user action, and the tagger re-checks granted status before any lookup.
  void setLocationTaggingEnabled(bool enabled) {
    final next = enabled && _locationTagger != null;
    if (!next) cancelLocationTagging();
    if (locationTaggingEnabled == next) return;
    locationTaggingEnabled = next;
    notifyListeners();
  }

  /// Starts one measurement session. Microphone permission is requested by
  /// [_meter.start] at this exact point of use, before any capture stream opens.
  /// Overlapping calls share the same attempt and cannot create two sessions.
  Future<MicrophoneAccessResult> start() {
    final pending = _startInFlight;
    if (pending != null) return pending;
    if (status != MonitoringStatus.idle || hasActiveTasks) {
      return Future<MicrophoneAccessResult>.value(
        MicrophoneAccessResult.started,
      );
    }
    final completer = Completer<MicrophoneAccessResult>();
    _startInFlight = completer.future;
    unawaited(_runStart(completer));
    return completer.future;
  }

  Future<void> _runStart(Completer<MicrophoneAccessResult> completer) async {
    try {
      final pendingStop = _stopInFlight;
      if (pendingStop != null) await pendingStop;
      if (status != MonitoringStatus.idle ||
          _meterRunning ||
          _readingSub != null ||
          _timer != null ||
          _resumeInFlight != null) {
        completer.complete(MicrophoneAccessResult.started);
        return;
      }

      final generation = ++_sessionGeneration;
      final now = _clock();
      startedAt = now;
      lastEndReason = null;
      interruptionNotice = null;
      _pausedDuration = Duration.zero;
      _pauseCount = 0;
      _pausedAt = null;
      _lastActiveSampleAt = now;
      status = MonitoringStatus.running;
      notifyListeners();

      // No location access during measurement: coarse-area tagging happens
      // once at completion via a single permissions-aware lookup.
      final result = await _meter.start();
      if (generation != _sessionGeneration || !isMonitoring) {
        // stop()/backgrounding ran while permission was open; release any
        // microphone stream that opened after the interruption.
        if (result == MicrophoneAccessResult.started) {
          await _stopMeterPlugin();
        }
        completer.complete(MicrophoneAccessResult.denied);
        return;
      }
      if (result != MicrophoneAccessResult.started) {
        _abortStart();
        completer.complete(result);
        return;
      }

      _subscribe(generation);
      _meterRunning = true;
      _startClock();
      _armWatchdog();
      notifyListeners();
      completer.complete(MicrophoneAccessResult.started);
    } catch (_) {
      // Release the native recorder even if the plugin failed mid-subscribe.
      _abortStart();
      await _stopMeterPlugin().catchError((_) {});
      if (!completer.isCompleted) {
        completer.complete(MicrophoneAccessResult.unavailable);
      }
    } finally {
      _startInFlight = null;
    }
  }

  /// Detaches the microphone and freezes stats/trend without ending the
  /// session. Elapsed active time excludes the pause.
  Future<void> pause() {
    final pending = _pauseInFlight;
    if (pending != null) return pending;
    if (!isMonitoring) return Future<void>.value();
    final completer = Completer<void>();
    _pauseInFlight = completer.future;
    unawaited(_runPause(completer));
    return completer.future;
  }

  Future<void> _runPause(Completer<void> completer) async {
    try {
      final now = _clock();
      _accumulateActiveClock(now);
      _lastActiveSampleAt = null;
      _pausedAt = now;
      _pauseCount++;

      _disarmWatchdog();
      _timer?.cancel();
      _timer = null;
      final subscription = _readingSub;
      _readingSub = null;
      final wasMeterRunning = _meterRunning;
      _meterRunning = false;
      status = MonitoringStatus.paused;
      notifyListeners();

      await subscription?.cancel();
      if (wasMeterRunning) await _stopMeterPlugin();
    } catch (error) {
      // Even if plugin cleanup reports an error, keep mic off and paused.
      if (_meterRunning) {
        _meterRunning = false;
        await _stopMeterPlugin();
      }
      interruptionNotice =
          'Monitoring paused, but microphone cleanup reported an error: $error. '
          'Capture is stopped; resume will request microphone access again before listening.';
    } finally {
      _pauseInFlight = null;
      if (!completer.isCompleted) completer.complete();
      notifyListeners();
    }
  }

  /// Resumes a paused session, re-checking microphone permission at the point
  /// of use. A revoked permission finalizes the same session once.
  Future<MicrophoneAccessResult> resume() {
    final pending = _resumeInFlight;
    if (pending != null) return pending;
    final completer = Completer<MicrophoneAccessResult>();
    _resumeInFlight = completer.future;
    unawaited(_runResume(completer));
    return completer.future;
  }

  Future<void> _runResume(Completer<MicrophoneAccessResult> completer) async {
    try {
      final pendingPause = _pauseInFlight;
      if (pendingPause != null) await pendingPause;
      final pendingStop = _stopInFlight;
      if (pendingStop != null) await pendingStop;
      if (!isPaused || _startInFlight != null) {
        completer.complete(MicrophoneAccessResult.started);
        return;
      }

      final generation = _sessionGeneration;
      final now = _clock();
      if (_pausedAt != null) {
        _pausedDuration += now.difference(_pausedAt!);
        _pausedAt = null;
      }
      _lastActiveSampleAt = now;
      status = MonitoringStatus.running;
      notifyListeners();

      final result = await _meter.start();
      if (generation != _sessionGeneration || !isMonitoring) {
        if (result == MicrophoneAccessResult.started) {
          await _stopMeterPlugin();
        }
        completer.complete(MicrophoneAccessResult.denied);
        return;
      }
      if (result != MicrophoneAccessResult.started) {
        await stop(
          reason: SessionEndReason.permissionRevoked,
          excludeResume: true,
          interruptionMessage: result == MicrophoneAccessResult.blocked
              ? 'Microphone access is blocked in device settings. '
                  'The session was saved and the microphone is off.'
              : 'Microphone permission was not granted. '
                  'The session was saved and the microphone is off.',
        );
        completer.complete(result);
        return;
      }

      _subscribe(generation);
      _meterRunning = true;
      _startClock();
      _armWatchdog();
      notifyListeners();
      completer.complete(MicrophoneAccessResult.started);
    } catch (_) {
      await stop(reason: SessionEndReason.streamError, excludeResume: true);
      if (!completer.isCompleted) {
        completer.complete(MicrophoneAccessResult.unavailable);
      }
    } finally {
      _resumeInFlight = null;
    }
  }

  /// Releases the microphone and timer synchronously, then persists exactly
  /// one numeric summary for this session (when at least one sample exists).
  /// Idempotent: overlapping calls from Stop, navigation, backgrounding or an
  /// interruption await the same single finalization.
  Future<void> stop({
    SessionEndReason reason = SessionEndReason.userStopped,
    String? interruptionMessage,
    // Set only by _runResume when it finalizes itself, to avoid awaiting its
    // own in-flight completer.
    bool excludeResume = false,
  }) {
    final inFlight = _stopInFlight;
    if (inFlight != null) return inFlight;
    if (!hasActiveTasks && status == MonitoringStatus.idle) {
      return Future<void>.value();
    }
    final generation = _sessionGeneration;
    if (_finalizedGeneration == generation) return Future<void>.value();
    _finalizedGeneration = generation;
    _sessionGeneration++;

    _disarmWatchdog();
    _timer?.cancel();
    _timer = null;
    final subscription = _readingSub;
    _readingSub = null;
    final wasMeterRunning = _meterRunning;
    _meterRunning = false;

    final ended = _clock();
    if (status == MonitoringStatus.running) {
      _accumulateActiveClock(ended);
    }
    _lastActiveSampleAt = null;
    _pausedAt = null;

    final start = startedAt ?? ended;
    final activeCandidate = elapsed < Duration.zero ? Duration.zero : elapsed;
    final end = ended.isBefore(start.add(activeCandidate))
        ? start.add(activeCandidate)
        : ended;
    final wallClock = end.difference(start);
    final active = activeCandidate > wallClock ? wallClock : activeCandidate;
    final pausedRatio = wallClock.inMicroseconds > 0
        ? _pausedDuration.inMicroseconds / wallClock.inMicroseconds
        : 0.0;
    final isValid = active >= NoiseThresholds.minValidSession &&
        pausedRatio <= NoiseThresholds.maxInterruptionRatio;

    status = MonitoringStatus.idle;
    lastEndReason = reason;
    interruptionNotice = reason.isInterruption
        ? (interruptionMessage ??
            '${reason.label}. The microphone is off and a numeric summary was saved locally.')
        : null;
    notifyListeners();

    final waitingStart = _startInFlight;
    final waitingResume = excludeResume ? null : _resumeInFlight;
    final waitingPause = _pauseInFlight;
    final meterStartPending = waitingStart != null ||
        waitingResume != null ||
        waitingPause != null;

    final completer = Completer<void>();
    _stopInFlight = completer.future;
    unawaited(_finalizeStop(
      generation: generation,
      subscription: subscription,
      wasMeterRunning: wasMeterRunning,
      waitingStart: waitingStart,
      waitingResume: waitingResume,
      waitingPause: waitingPause,
      meterStartPending: meterStartPending,
      start: start,
      end: end,
      active: active,
      isValid: isValid,
      reason: reason,
      completer: completer,
    ));
    return completer.future;
  }

  Future<void> _finalizeStop({
    required int generation,
    required StreamSubscription<RelativeNoiseEstimate>? subscription,
    required bool wasMeterRunning,
    required Future<MicrophoneAccessResult>? waitingStart,
    required Future<MicrophoneAccessResult>? waitingResume,
    required Future<void>? waitingPause,
    required bool meterStartPending,
    required DateTime start,
    required DateTime end,
    required Duration active,
    required bool isValid,
    required SessionEndReason reason,
    required Completer<void> completer,
  }) async {
    try {
      await subscription?.cancel();
      if (wasMeterRunning) await _stopMeterPlugin();
      if (meterStartPending) {
        // Wait for any permission dialog or pause cleanup that was open when
        // stop() was called to settle: those paths release the plugin stream.
        if (waitingStart != null) await waitingStart;
        if (waitingResume != null) await waitingResume;
        if (waitingPause != null) await waitingPause;
        if (_meterRunning) await _stopMeterPlugin();
      }

      // Never persist an empty 0 dB summary when no numeric sample was produced
      // (e.g. permission pending, denied, or immediate navigation away).
      if (generation == _finalizedGeneration && sampleCount > 0) {
        // Optional coarse-area tag: one-shot, permission-checked lookup only
        // after an explicit user Stop (never on navigation, backgrounding or
        // interruption). No continuous tracking, no routes, no precise
        // coordinates persisted. Any in-flight lookup is cancelled if the user
        // navigates away, backgrounds the app or turns off area tagging.
        final tagGeneration = ++_locationTaggingGeneration;
        if (reason == SessionEndReason.userStopped &&
            locationTaggingEnabled &&
            _locationTagger != null) {
          _locationTaggingInFlight = true;
          notifyListeners();
          try {
            final tagging = await _locationTagger!.tagCompletedSession();
            if (tagGeneration != _locationTaggingGeneration) {
              // Tagging was cancelled; save the numeric summary without a cell.
              _areaCellId = null;
            } else {
              lastLocationTaggingOutcome = tagging.outcome;
              _areaCellId = tagging.cell?.id;
              locationTaggingNotice = _locationTaggingMessage(tagging.outcome);
            }
          } catch (error) {
            // Safety fallback: never retain or persist a precise location.
            if (tagGeneration == _locationTaggingGeneration) {
              lastLocationTaggingOutcome = LocationTaggingOutcome.noFix;
              locationTaggingNotice =
                  'Optional coarse area tag failed safely: $error. '
                  '${AppStrings.locationTaggingSkipped} '
                  'No location processing remains active.';
            }
            _areaCellId = null;
          } finally {
            if (tagGeneration == _locationTaggingGeneration) {
              _locationTaggingInFlight = false;
              notifyListeners();
            }
          }
        } else {
          lastLocationTaggingOutcome =
              locationTaggingEnabled ? LocationTaggingOutcome.unavailable : null;
          locationTaggingNotice = locationTaggingEnabled
              ? reason == SessionEndReason.userStopped
                  ? '${AppStrings.locationUnavailable} ${AppStrings.locationTaggingSkipped}'
                  : 'No location lookup was started because this session ended '
                      'before you tapped Stop. ${AppStrings.locationTaggingSkipped}'
              : null;
          _areaCellId = null;
        }

        final session = NoiseSession(
          id: _uuid.v4(),
          startedAt: start,
          endedAt: end,
          averageDb: _dbSum / sampleCount,
          peakDb: peakDb,
          hornCount: hornCount,
          sampleCount: sampleCount,
          areaCellId: _areaCellId,
          activeDuration: active,
          pauseCount: _pauseCount,
          endReason: reason,
          isValid: isValid,
        );
        await _sessionRepository?.saveSession(session);
        lastSession = session;
        _onSessionSaved?.call(session);
      }
    } catch (error) {
      // Microphone is already stopped before save; keep that guarantee explicit.
      interruptionNotice =
          '${AppStrings.sessionSaveFailed} Exact error: $error.';
      lastSession = null;
    } finally {
      _resetCounters();
      _stopInFlight = null;
      if (!completer.isCompleted) completer.complete();
      notifyListeners();
    }
  }

  /// Clears a displayed interruption notice without changing saved history.
  void clearInterruptionNotice() {
    if (interruptionNotice == null) return;
    interruptionNotice = null;
    notifyListeners();
  }

  void clearLocationTaggingNotice() {
    if (locationTaggingNotice == null) return;
    locationTaggingNotice = null;
    notifyListeners();
  }

  String? _locationTaggingMessage(LocationTaggingOutcome outcome) {
    final suffix =
        ' ${AppStrings.locationTaggingSkipped} No location processing remains active.';
    return switch (outcome) {
      LocationTaggingOutcome.tagged => null,
      LocationTaggingOutcome.permissionNotGranted =>
        '${AppStrings.locationDenied}$suffix',
      LocationTaggingOutcome.blocked =>
        '${AppStrings.locationBlocked}$suffix',
      LocationTaggingOutcome.unavailable =>
        '${AppStrings.locationUnavailable}$suffix',
      LocationTaggingOutcome.serviceDisabled =>
        '${AppStrings.locationServicesOff}$suffix',
      LocationTaggingOutcome.noFix =>
        '${AppStrings.locationNoFix}$suffix',
    };
  }

  void _abortStart() {
    _disarmWatchdog();
    _timer?.cancel();
    _timer = null;
    _readingSub?.cancel();
    _readingSub = null;
    status = MonitoringStatus.idle;
    _resetCounters();
    notifyListeners();
  }

  void _startClock() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void _accumulateActiveClock(DateTime now) {
    final previous = _lastActiveSampleAt;
    if (previous != null) {
      final delta = now.difference(previous);
      if (delta > Duration.zero) elapsed += delta;
    }
    _lastActiveSampleAt = now;
  }

  void _onTick() {
    if (status != MonitoringStatus.running) return;
    final now = _clock();
    final previous = _lastActiveSampleAt;
    // On a device the clock delta is used; Flutter widget tests advance timers
    // without advancing DateTime.now(), so at least one second is accounted.
    final delta = previous == null
        ? const Duration(seconds: 1)
        : now.difference(previous) >= const Duration(seconds: 1)
            ? now.difference(previous)
            : const Duration(seconds: 1);
    elapsed += delta;
    _lastActiveSampleAt = now;
    // The 1 Hz reading stream already rebuilds listeners on a healthy session.
    // Only notify from the clock when no reading arrived within one sample
    // interval (e.g. stream stall), or when the test clock is static while
    // fake timers advance elapsed time.
    final lastReading = _lastReadingNotifyAt;
    final sinceReading = lastReading == null ? null : now.difference(lastReading);
    // Coalesce a clock tick that lands right after a 1 Hz reading; if no
    // reading arrived within 75% of the sample interval, still repaint the
    // elapsed display rather than appearing frozen during a stream stall.
    final readingCooldown = NoiseThresholds.sampleInterval ~/ 4 * 3;
    if (sinceReading == null ||
        sinceReading >= readingCooldown ||
        // Widget tests advance fake timers without advancing DateTime.now().
        sinceReading <= Duration.zero) {
      notifyListeners();
    }
  }

  void _armWatchdog() {
    _disarmWatchdog();
    _watchdog = Timer(streamStallTimeout, () {
      unawaited(stop(
        reason: SessionEndReason.streamStalled,
        interruptionMessage:
            'No microphone updates for ${streamStallTimeout.inSeconds} seconds. '
                'The session was saved and the microphone is off.',
      ));
    });
  }

  void _disarmWatchdog() {
    _watchdog?.cancel();
    _watchdog = null;
  }

  /// Serializes native plugin stops so pause and stop cannot call stop() twice.
  Future<void> _stopMeterPlugin() {
    final pending = _meterStopInFlight;
    if (pending != null) return pending;
    final completer = Completer<void>();
    _meterStopInFlight = completer.future;
    unawaited(_meter.stop().then(
      (_) {
        _meterStopInFlight = null;
        if (!completer.isCompleted) completer.complete();
      },
      onError: (Object error, StackTrace stack) {
        _meterStopInFlight = null;
        if (!completer.isCompleted) {
          completer.completeError(error, stack);
        }
      },
    ));
    return completer.future;
  }

  void _subscribe(int generation) {
    _readingSub?.cancel();
    _readingSub = _meter.readings.listen(
      (estimate) => _onReading(estimate, generation),
      onError: (Object error) => unawaited(stop(
        reason: SessionEndReason.streamError,
        interruptionMessage:
            'Microphone capture stopped unexpectedly ($error). '
                'The session was saved and the microphone is off.',
      )),
      cancelOnError: true,
    );
  }

  void _onReading(RelativeNoiseEstimate estimate, int generation) {
    if (generation != _sessionGeneration || status != MonitoringStatus.running) {
      return;
    }
    _armWatchdog();
    confidence = estimate.confidence;
    limitations = estimate.limitations;
    final reading = estimate.toReading();
    _trend.add(reading.db);
    if (_trend.length > maxTrendSamples) {
      _trend.removeAt(0);
    }
    _dbSum += reading.db;
    sampleCount++;
    currentDb = reading.db;
    averageDb = _dbSum / sampleCount;
    if (reading.db > peakDb) peakDb = reading.db;
    if (_detector.evaluate(reading) != null) hornCount++;
    _lastReadingNotifyAt = _clock();
    notifyListeners();
  }

  void _resetCounters() {
    _timer?.cancel();
    _timer = null;
    _disarmWatchdog();
    _readingSub?.cancel();
    _readingSub = null;
    _trend.clear();
    _dbSum = 0;
    _areaCellId = null;
    startedAt = null;
    currentDb = 0;
    averageDb = 0;
    peakDb = 0;
    hornCount = 0;
    sampleCount = 0;
    elapsed = Duration.zero;
    _pausedDuration = Duration.zero;
    _pauseCount = 0;
    _lastActiveSampleAt = null;
    _pausedAt = null;
    _lastReadingNotifyAt = null;
    confidence = null;
    limitations = <MeasurementLimitation>{};
    _meterRunning = false;
    _locationTaggingInFlight = false;
    _detector.reset();
  }

  @override
  void dispose() {
    cancelLocationTagging();
    _timer?.cancel();
    _watchdog?.cancel();
    _readingSub?.cancel();
    if (_meterRunning) {
      _meterRunning = false;
      unawaited(_meter.stop());
    }
    if (_ownsMeter) {
      unawaited(_meter.dispose());
    }
    super.dispose();
  }
}
