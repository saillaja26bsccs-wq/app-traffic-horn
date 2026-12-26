# Session History & Saved Places

The **History** destination (`SessionHistoryScreen`) gives users direct control
over the minimal local records HonkLess stores. It has two tabs:
**Measurement summaries** and **Saved places**.

## Measurement summaries
- Lists locally stored `userGenerated` `NoiseSession` summaries from
  `UserDataSessionRepository` (`LocalNoiseSessionRepository`), newest first.
- Every card shows the derived numeric summary, UTC timestamps, active
  duration, validity, `dB rel.` average/peak, heuristic horn count and optional
  broad ~2.2 km cell (`areaCellId`).
- Users may:
  - **Edit label / area**: add, change or clear a short personal label
    (`<= 60` characters) and keep or remove the optional coarse area cell.
  - **Delete** one summary (with confirmation) or **Delete all** (with
    confirmation). Deleting a session also removes its local reward claim via
    `UserDataRewardRepository.deleteClaimForSession`, so reward totals and
    aggregated areas recompute only from remaining sessions.
- Derived numeric estimates, UTC timestamps, validity and provenance are
  immutable so history and reward calculations stay auditable. The edit dialog
  states this explicitly.
- When no real sessions exist, an explicitly labelled demo summary
  (`DemoSessionContent.demoSession`, `RecordOrigin.demo`) is shown; it cannot be
  edited or deleted and is never persisted as user data.
- Loading, exact-error + retry, populated and empty states are implemented.

## Saved places
- `NoHonkingZone` cards on the Zones screen offer **Save place** /
  **Saved place · remove**, backed by `SavedZoneRepository`
  (`LocalSavedZoneRepository`). A `View saved places` button links to History's
  Saved places tab.
- A `SavedZoneBookmark` persists **only**:
  - `zoneId` — reference to an existing zone entry;
  - optional short personal label (`<= 60` characters);
  - `savedAt` — UTC timestamp of the first save.
- Coordinates, `ruleText`, `effectiveHours`, `source`, `verifier`,
  `verifiedAt`, `status` and `updatedAt` are **never copied into bookmarks**.
  They are resolved at display time from `ZoneRepository`, preserving
  `ZoneDemoContent.demonstrationFrom` normalization and attribution guardrails.
- Users may edit or clear the personal label, remove an individual bookmark, or
  clear all bookmarks. Removing a bookmark never deletes the underlying zone
  entry. A missing zone is shown as "Saved zone no longer available".
- Loading, exact-error + retry, populated and empty states (with a link to
  browse zones) are implemented.

## Minimal-data guarantees
- The only persisted collections are `noise_sessions`, `reward_transactions`,
  `zone_bookmarks`, consent/preferences and aggregated hotspot caches.
- Serialized `NoiseSession` and `SavedZoneBookmark` rows contain no audio data,
  PCM buffers, transcripts, exact coordinates, routes or personal identifiers.
- `LocalNoiseSessionRepository` rejects `RecordOrigin.demo`/`sample` writes and
  ignores edits/deletions of illustrative rows.
- Out-of-app actions (`AppShell._onUserDataChanged`) refresh cached Home,
  Noise Map, insights and Rewards views; `SettingsScreen`'s
  **Delete local data** clears `zone_bookmarks` together with all other local
  collections and mentions saved places in its confirmation dialog.
