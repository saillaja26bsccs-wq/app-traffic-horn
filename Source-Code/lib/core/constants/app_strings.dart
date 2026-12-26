class AppStrings {
  AppStrings._();

  static const appName = 'HonkLess';
  static const measurementDisclaimer =
      'Noise levels are approximate, relative on-device estimates that vary by phone and environment. No acoustic calibration has been performed; this is not a certified or legal sound meter.';
  static const measurementEstimateLabel = 'Relative noise level (uncalibrated)';
  static const measurementEstimateCaption =
      'Approximate relative level · uncalibrated · varies by phone and environment';
  static const measurementMethodSummary =
      'Method: short-lived microphone buffers are reduced to RMS amplitude, '
      'mapped to a relative logarithmic index (20·log10(RMS) + 100, clamped 30–110), '
      'then smoothed with a 2-second exponential moving average. '
      'The arbitrary +100 anchor is not an SPL reference; absolute values are '
      'not calibrated decibels. Use changes on the same phone, not absolute levels.';
  static const audioPrivacyNotice =
      'Short-lived audio samples are processed on your device for numeric noise estimates only. '
      'No audio is recorded, saved or transcribed. The microphone is released on Stop, '
      'when you leave this screen, or when the app goes into the background.';
  static const zoneDisclaimer =
      'No-honking zone information is informational. Only attributed, verified records from '
      'an authoritative source are labelled Verified; demonstration entries are examples, '
      'not official restrictions. Always follow posted signs and local laws.';
  static const zoneDemoNotice =
      'Demonstration entries show how designated areas near hospitals, schools and other '
      'locations would appear. They are not official no-honking zones and assert no legal '
      'restriction, hours or enforcement.';
  static const privacyNotice =
      'HonkLess processes short-lived microphone audio on-device to estimate approximate relative noise levels. No audio is recorded, stored, uploaded or transcribed. Only derived numeric metrics and an optional broad ~2.2 km area tag may be saved locally, and the microphone is released when monitoring stops, you navigate away, or the app is backgrounded. Aggregated area/time-window readings are opt-in only; no continuous routes, exact home/work locations or individual travel histories are stored or shared.';
  static const rewardsTransparency =
      'Rewards are transparent, versioned (v1) participation credits based on '
      'numeric on-device estimates. Published rules and exact point breakdowns '
      'are shown with every claim. Points have no cash value in v1.';
  static const rewardsNoDriverAttribution =
      'A phone cannot reliably identify which driver caused a horn sound. '
      'Horn-like spikes describe the surrounding sound environment only; '
      'HonkLess never detects, blames or punishes an individual driver.';
  static const rewardsEligibility =
      'Eligibility: a completed, valid, user-generated session with at least '
      '5 active monitored minutes and 60 numeric estimates. Interrupted, '
      'invalid, in-progress and demo/sample sessions are excluded.';
  static const rewardsRules =
      'v1 rules (max 35 points, no penalties): quiet average ≤ 55 dB rel. '
      '(uncalibrated same-phone proxy) +20; ≤ 1.0 heuristic horn-like spikes '
      'per 10 active minutes +10; improvement of ≥ 3 dB rel. versus your '
      'previous eligible session on this phone +5. Missing a rule earns 0, '
      'never negative points.';
  static const rewardsUncertainty =
      'Uncertainty: dB rel. values are uncalibrated estimates that vary by '
      'phone and environment. Averages are a coarse proxy, not per-sample '
      'proof of quiet driving, and ambient horns from other vehicles can '
      'affect counts.';
  static const rewardsDuplicatePrevention =
      'Duplicate and invalid claims: each claim uses the deterministic key '
      '"reward:<policy>:<session id>" and is stored only once. A stored claim '
      'for the same session or key blocks retries, and the repository rejects '
      'conflicting IDs. Deduplication is local to this device; deleting local '
      'data clears the reward ledger.';
  static const rewardsNonMonetary =
      'Prototype rewards are non-monetary participation credits, badges and '
      'progress only. No cash, gift cards, vouchers or prizes are offered '
      'unless a real approved reward provider is integrated and disclosed '
      'here.';
  static const rewardsDemoNotice =
      'Illustrative demo rewards — not your points, badges or progress. These '
      'examples show how earned awards, badges, progress and rule explanations '
      'appear; they are demonstrations only and have no monetary value.';

  // Aggregated insights screen
  static const insightsNotOfficialSurvey =
      'Prototype aggregated insights are exploratory, on-device estimates only. '
      'This is NOT an official city noise survey, not a municipal or academic '
      'measurement campaign, and not calibrated or certified decibel data. '
      'Do not use these figures for regulatory, planning, enforcement or legal '
      'decisions.';
  static const insightsPrivacyNotice =
      'Only broad ~2.2 km area cell IDs and coarse 6-hour or 1-day time buckets '
      'are shown. No names, accounts, device IDs, session IDs, precise GPS '
      'coordinates, continuous routes, home/work locations or individual travel '
      'histories are included or exposed.';
  static const insightsDemoNotice =
      'Illustrative demo insights — not your measurements and not real city '
      'noise data. These examples show how broad-area trends, sample counts '
      'and confidence labels appear; they have no official or statistical '
      'authority.';

  // History & saved places
  static const historyMinimalDataNotice =
      'Only numeric measurement summaries, UTC timestamps, active duration, '
      'validity, an optional short personal label and an optional broad ~2.2 km '
      'area cell are stored locally. Raw microphone audio is never saved, '
      'uploaded or transcribed. Estimated levels are derived values and cannot '
      'be edited; you can add or change a personal label, remove the broad area '
      'cell from a session, or delete sessions at any time. Deleting a session '
      'also removes its reward claim and contribution to aggregated areas.';
  static const savedPlacesNotice =
      'Saved places store only the referenced zone ID, an optional short '
      'personal label and the UTC save time. Exact zone coordinates, rules, '
      'sources and verification status always come from the zone data itself '
      'and cannot be edited here. Removing a bookmark deletes only your '
      'bookmark, not the underlying zone entry.';

  // Settings: data management & privacy boundaries
  static const settingsOnDeviceList =
      'What remains on this device:\n'
      '• Numeric measurement summaries (dB rel. average/peak, horn count, sample '
      'count, UTC times, active duration, validity), an optional <= 60-character '
      'personal label and an optional broad ~2.2 km area cell.\n'
      '• Local non-monetary reward claims with deterministic claim keys and '
      'numeric rule inputs.\n'
      '• Saved-place bookmarks (zone ID, optional personal label, UTC save time).\n'
      '• Locally computed aggregate hotspot/insight caches, previously cached '
      'map/insights summaries and cached zone guides (each labelled with its '
      'last-updated UTC time), and bundled demonstration seed data.\n'
      '• Privacy consent, onboarding completion, and theme/accessibility '
      'preferences.\n'
      'Raw microphone audio is never saved, uploaded or transcribed. No account, '
      'advertising ID, analytics or tracking profile is created.';
  static const settingsBackendList =
      'What may be shared with a backend:\n'
      '• Today: nothing. HonkLess has no backend account, no cloud upload, no '
      'analytics or tracking SDK, and no notification service.\n'
      '• Only if you turn on "Share anonymized metrics for hotspots" AND a '
      'future backend is explicitly integrated: aggregate counts and average '
      'dB rel. for a broad ~2.2 km area cell and coarse 6-hour/1-day time '
      'bucket, published only with >= 20 samples from >= 3 distinct sessions.\n'
      '• Never shared: raw audio, transcripts, precise GPS coordinates, '
      'continuous routes, home/work locations, individual travel histories, '
      'session IDs, personal labels, reward claims, bookmarks or device IDs.\n'
      'In this prototype the opt-in only enables local preparation of '
      'shareable aggregates; no network transmission occurs.';
  static const settingsNotificationsNotice =
      'Off in this prototype. HonkLess has no notification service and does not '
      'request OS notification permission, send push alerts, run background '
      'reminders, or track notification engagement.';
  static const settingsPermissionsNotice =
      'Status checks never trigger an OS permission prompt. Microphone access '
      'is requested only when you tap Start monitoring, and optional location '
      'only when you tap Enable location.';
  static const settingsClearDataConfirm =
      'This permanently deletes locally stored measurement summaries, personal '
      'labels, coarse area cells, reward claims, saved-place bookmarks, '
      'aggregate caches, cached map/zone summaries and cached guides, and '
      'resets privacy choices (including hotspot sharing '
      'opt-in). What remains: the installed app, bundled demonstration zone '
      'examples, OS permission settings you granted, the onboarding-completed '
      'flag, and your theme/accessibility preferences. There is no account or '
      'server copy to delete.';

  // Offline behavior & cached content
  static const offlineAvailableNotice =
      'Settings, theme and accessibility preferences, measurement summaries, '
      'saved-place bookmarks, reward claims, bundled guides and previously '
      'cached map/zone summaries are stored on this device and remain usable '
      'without a network connection.';
  static const offlineRemoteNotice =
      'Background map tiles and any future remote zone feed need a connection. '
      'When they are unavailable, HonkLess shows only a matching previously '
      'cached summary with its last-updated time — or an explicit unavailable '
      'message. Illustrative demo content is never substituted automatically '
      'for missing live information.';
  static const offlineSummaryNotice =
      'Showing a previously cached summary for this exact source and time '
      'period. It is not live: newer measurements are not included.';
  static const offlineZoneGuideNotice =
      'Showing a previously cached zone guide. Zone rules and sources may have '
      'changed since this copy was saved; always follow posted signs and local '
      'laws.';
  static const offlineGuidesNotice =
      'Guides are bundled inside the app and work offline: measurement method '
      'and limitations, privacy and data boundaries, reward rules, zone '
      'disclaimer, location privacy and permission help. No account or cloud '
      'sync is needed.';

  // Home screen
  static const homeIntro =
      'Estimate surrounding traffic and horn noise with your microphone, explore noisy junction areas, check no-honking zones, and earn transparent quiet-driving rewards.';
  static const demoLabel = 'Demo';
  static const demoNotice =
      'No recorded sessions yet. The figures below are illustrative demo content, not your real measurements.';
  static const sampleNotice =
      'Sample and demo records are illustrative, not your real measurements.';

  // Map screen
  static const mapEvidenceNotice =
      'Areas show aggregated, uncalibrated relative estimates for broad ~2.2 km '
      'cells in coarse time buckets. A single reading is never proof that a '
      'junction is noisy; an area appears only with at least 20 samples from '
      '3 distinct sessions. Confidence describes sample/session coverage, not '
      'acoustic accuracy.';
  static const mapDemoNotice =
      'Illustrative demo areas — not your measurements. Demo values are '
      'examples for exploring the map and list views only.';
  static const mapNoDataNotice =
      'No aggregated areas meet the evidence threshold yet. Areas appear after '
      'at least 20 samples from 3 distinct sessions in one broad ~2.2 km cell '
      'and coarse time bucket. Start measuring with optional area tagging, or '
      'explore clearly labelled illustrative demo areas.';

  // First-use onboarding
  static const onboardingTitle = 'How HonkLess protects your privacy';
  static const onboardingIntro =
      'HonkLess estimates surrounding traffic and horn noise on your device. Permissions are requested only when you open the feature that uses them — never on startup.';
  static const onboardingMicrophoneTitle = 'Microphone (only while measuring)';
  static const onboardingMicrophoneBody =
      'Used on-device only while monitoring is active to estimate approximate relative noise levels and detect horn-like spikes. Short-lived audio samples are discarded immediately after processing; no audio is recorded, saved, uploaded or transcribed. No acoustic calibration has been performed.';
  static const onboardingLocationTitle = 'Location (optional)';
  static const onboardingLocationBody =
      'Only if you allow it, a single low-accuracy check after a completed session attaches a broad ~2.2 km map area for aggregate hotspot reporting. No continuous tracking; precise GPS coordinates, home/work locations and travel routes are never stored.';
  static const onboardingProcessedTitle = 'What is processed on-device';
  static const onboardingProcessedBody =
      'Numeric relative level estimates (average/peak), horn event counts, session duration and validity, a broad area cell (optional), and rule-based reward points.';
  static const onboardingNotCollectedTitle = 'What is not collected';
  static const onboardingNotCollectedBody =
      'No audio recordings, no continuous background listening, no continuous routes or individual travel histories, no exact home/work locations, no contacts or photos, and no automatic sharing — aggregate area/time-window sharing is opt-in only.';
  static const onboardingGetStarted = 'Get started';
  static const onboardingWithoutLocation = 'Continue without location';

  // Permission denied / unavailable copy
  static const microphoneDenied =
      'Microphone access is needed to estimate noise. Nothing was recorded. '
      'Tap Start monitoring to allow access when prompted, or open device '
      'settings if you changed your mind.';
  static const microphoneBlocked =
      'Microphone access is blocked in device settings, so monitoring cannot start. '
      'No audio is being captured. Open device settings to allow microphone '
      'access for HonkLess, then return and tap Start monitoring.';
  static const microphoneUnavailable =
      'Microphone measurement is unavailable on this device/browser preview, so no '
      'audio is being captured. Open HonkLess on an Android device with a working '
      'microphone to measure noise.';
  static const microphoneStartFailed =
      'Monitoring could not start because the microphone could not be opened. '
      'No audio is being captured. Check that no other app is using the microphone, '
      'then tap Start monitoring again.';
  static const locationDenied =
      'Continuing without location. No GPS/location is being read. Sessions will be '
      'saved without a coarse junction area. You can tap Enable location later if you want an optional broad ~2.2 km area tag.';
  static const locationBlocked =
      'Location is blocked in device settings, so no location is being read. '
      'Enable location for HonkLess in device settings to add an optional broad '
      '~2.2 km area tag, or continue without a junction area.';
  static const locationUnavailable =
      'Location is unavailable on this device/browser preview. No location is being '
      'read. You can continue without a broad area tag.';
  static const locationServicesOff =
      'Location services are turned off, so no GPS fix was read. Turn on device '
      'location services and try again, or continue without a broad area tag.';
  static const locationNoFix =
      'A coarse area tag could not be determined this time (no location fix). '
      'No precise coordinates were saved. You can continue without an area tag '
      'or try again on the next completed session.';
  static const locationTaggingSkipped =
      'No broad area tag was added to the last saved session. The numeric session '
      'summary was still saved locally.';
  static const sessionSaveFailed =
      'The session summary could not be saved locally. The microphone is off. '
      'Check available device storage, then start a new session.';
}
