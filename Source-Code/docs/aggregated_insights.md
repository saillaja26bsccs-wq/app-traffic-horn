# Aggregated Insights (Prototype)

## Scope and disclaimer
`AggregatedInsightsScreen` shows broad-area hotspot trends over coarse time
periods. It is an **exploratory, on-device prototype view**, **NOT an official
city noise survey**, not a municipal or academic measurement campaign, and not
calibrated or certified decibel data. These figures must not be used for
regulatory, planning, enforcement or legal decisions. All levels are
uncalibrated `dB rel.` estimates; see `docs/noise_estimation_method.md`.

## Aggregate-only data contract
- Input is limited to published `NoiseHotspot` aggregates from
  `HotspotRepository` (real user-generated buckets from `HotspotAggregator`, or
  opt-in illustrative `DemoInsightsRepository` records).
- `AggregatedInsightsService` projects each aggregate into an `InsightBucket`
  containing only a coarse ~2.2 km two-decimal `areaCellId`, the coarse
  `windowStart`/`windowEnd` bucket, aggregate average `dB rel.`, sample count,
  distinct-session count, horn-event count and `RecordOrigin`.
- Non-coarse cell IDs are rejected defensively. No names, accounts, device IDs,
  session IDs, precise coordinates, continuous routes, home/work locations or
  individual travel histories exist in the model or UI.

## Time periods, sample counts and confidence
- Time period: `24 hours` (6-hour coarse buckets) or `7 days` (1-day coarse
  buckets).
- A bucket is published only at `>= 20` numeric samples from `>= 3` distinct
  sessions (`RewardConstants.minSamplesForHotspot` / `minSessionsForHotspot`).
- `HotspotConfidence` (`Low` / `Moderate` / `High coverage`) describes **sample
  and distinct-session coverage only**, never acoustic accuracy. Every bucket
  prints its sample count, distinct-session count, percentage of the strong
  coverage targets, exact coarse UTC period and coverage description.
- `InsightTrend` (`Rising` / `Falling` / `Steady` / `Insufficient`) compares the
  earliest and latest qualifying buckets of one broad area using
  `InsightConstants.trendDeltaDbRel` (3.0 `dB rel.`) and
  `minBucketsForTrend` (2). If either endpoint lacks evidence, no trend
  direction is claimed.

## Filters and states
- Filters: time period, coverage/confidence label, noise band (`dB rel.`),
  broad area cell dropdown, and sort order (highest level, most samples, most
  recent period), plus `Clear filters`. Filtering only hides existing buckets;
  it never changes aggregate values or reintroduces session-level data.
- States: `LoadingState`, exact error message + working `Try again`,
  no-data state (with opt-in labelled demo preview), and no-matching-filters
  state.

## Illustrative demo preview
`View illustrative demo insights` loads `DemoInsightsRepository` (`RecordOrigin.demo`)
with rising, falling and steady example trends. It is opt-in, labelled `Demo`
with an explicit notice that it is not the user's measurements and not real city
noise data, and is never mixed into real totals or rewards.

## Navigation
Reached from the Home row **Aggregated insights**, from the **View aggregated
insights** button on `NoiseMapScreen`, and via `AppDestination.insights` in
`AppShell` (back-aware via `PopScope` and AppBar back/home actions).
