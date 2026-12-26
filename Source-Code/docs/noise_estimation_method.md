# Noise estimation method (HonkLess v1)

## Status: uncalibrated relative estimate

HonkLess v1 reports **approximate, relative sound-level readings** (`dB rel.`).
It has **not** been calibrated against a reference sound level meter or a known
calibration tone (for example 94 dB SPL @ 1 kHz). Values are **not calibrated
or certified decibels (dB SPL)** and must not be used for legal, occupational,
or regulatory noise assessment. Compare *changes and trends on the same phone*
rather than absolute numbers across devices.

The single processing implementation is
`lib/features/monitoring/domain/services/relative_noise_estimator.dart`, with
pure math in `lib/core/utils/db_calculator.dart`. The native adapter
`lib/features/monitoring/data/noise_meter_service_impl.dart` feeds it from
`audio_streamer`.

## Input

- Only during an active monitoring session, after the user grants `RECORD_AUDIO`
  at the point of use (`Start monitoring` / `Resume`).
- `audio_streamer` emits short-lived buffers of normalized PCM samples in
  `[-1, 1]` (native 16-bit PCM divided by 2^15) at ~44.1 kHz.
- Each buffer is processed synchronously on-device and then discarded. No PCM
  buffer is retained, written to disk, uploaded, played back, or transcribed.
- Non-finite samples are ignored; out-of-range samples are clamped to `[-1, 1]`.
  Empty buffers or buffers with no finite samples yield **no reading** instead of
  a fabricated silence value.

## Step 1 — RMS amplitude

For `N` valid normalized samples `x_i`:

```text
rms = sqrt( (sum over i of x_i^2) / N ),    0 <= rms <= 1
```

RMS (energy average) is used rather than peak amplitude so a single transient
sample cannot dominate the level of a whole buffer.

## Step 2 — Relative logarithmic level index

```text
L_raw = clamp( 20 * log10(max(rms, 1e-5)) + 100, 30, 110 )
```

- `1e-5` avoids `log10(0)` and is near the quiet floor of a phone microphone.
- `+100` is an **arbitrary display anchor** chosen so full scale (`rms = 1.0`)
  maps to `100 dB rel.`, keeping numbers convenient for trend reading. It is
  **not** a 94 dB SPL reference and includes no microphone sensitivity, device
  gain, Automatic Gain Control (AGC), or frequency weighting (A/C/Z).
- Doubling RMS amplitude raises the index by ~6.0 units; a 10x increase raises
  it by exactly 20 units.
- Bands (`Quiet` < 55, `Moderate` < 70, `Loud` < 85, `Very loud` >= 85) are
  **relative category labels** on this index, not calibrated SPL thresholds.

## Step 3 — Smoothing rapid fluctuations

A time-aware exponential moving average (EMA) damps short bursts and frame
jitter:

```text
alpha = 1 - exp(-dt / tau),     tau = 2 seconds
S_t   = alpha * L_raw + (1 - alpha) * S_(t-1)
```

- The **first** buffer initializes `S_0 = L_raw` (no warm-up bias).
- `dt` is clamped to `[0.2 s, 5.0 s]` so irregular buffer delivery or a pause
  cannot cause a sudden artificial jump.
- Every buffer feeds the estimator continuously; `NoiseMeterServiceImpl` emits
  only the most recent smoothed estimate at 1 Hz
  (`NoiseThresholds.sampleInterval`), keeping the UI calm without discarding
  smoothing detail.
- `reset()` clears the EMA and warm-up counters whenever monitoring stops, so a
  new session starts fresh.

## Step 4 — Measurement confidence and limitations

`MeasurementConfidence` (`limited`, `moderate`, `good`) is a **heuristic
signal-quality indicator**, not an accuracy probability or calibration claim.

| Confidence | Conditions |
|---|---|
| `limited` | Fewer than 5 buffers processed, RMS near the assumed noise floor with instability, frame-to-frame jitter > 8 units, or near clipping (peak >= 0.98). |
| `moderate` | At least 5 stable buffers; not `good` yet. |
| `good` | At least 12 buffers, smoothed jitter <= 3 units, no near-clipping and not near the noise floor. Means "stable relative reading on this phone" only. |

Jitter is an EMA of `|L_raw - S_(t-1)|` with weight `0.3` on the latest
deviation.

Active `MeasurementLimitation` values are always shown on the live measurement
screen and always include `noCalibration`:

- `noCalibration` — relative to this phone only; no calibrated/certified dB SPL.
- `fewSamples` — warming up; more samples needed before the trend stabilizes.
- `veryQuietSignal` — RMS < `1e-4` (-80 dBFS relative to full scale), near the
  phone microphone noise floor.
- `nearClipping` — a sample reached >= `0.98` normalized amplitude; the
  microphone or AGC may be saturating.
- `unstableSignal` — rapid frame-to-frame variation; the smoothed value may lag
  sudden changes.

## Known limitations

- Phone microphones, OS gain/AGC, wind noise, housing and placement cause large
  device-to-device differences; readings are comparable **within one session on
  one device** at best.
- No A-weighting or octave-band analysis is performed.
- Smoothing introduces lag on sudden horn-like spikes; horn detection is a
  separate, configurable heuristic (MIC-3).
- The 55 / 70 / 85 band guides and reward thresholds are product heuristics on
  the relative index, not regulatory limits.

## What real calibration would require (not performed in v1)

1. A calibrated reference sound level meter and a known acoustic source /
   calibration tone (e.g. 94 dB SPL @ 1 kHz) at a fixed distance and orientation.
2. Per-device or per-device-model offset and linearity measurements across the
   operating range, plus AGC behaviour documentation.
3. Repeatable field tests across multiple phones, environments and wind
   conditions, with documented uncertainty bounds.
4. Only after those steps are actually completed and documented could absolute
   dB SPL claims or certification be considered. Until then, every UI surface
   must keep the `dB rel.` label and the uncalibrated disclaimer.
