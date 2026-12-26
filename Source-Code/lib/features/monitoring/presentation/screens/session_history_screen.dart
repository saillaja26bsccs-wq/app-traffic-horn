import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_icons.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/models/model_validation.dart';
import '../../../../core/services/app_dependencies.dart';
import '../../../../core/utils/error_messaging.dart';
import '../../../../shared/demo/demo_session_content.dart';
import '../../../../shared/widgets/cached_data_notice.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/widgets/loading_state.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/session_summary_card.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../../../shared/widgets/warning_banner.dart';
import '../../../rewards/domain/repositories/reward_repository.dart';
import '../../../zones/data/zone_guide_cache.dart';
import '../../../zones/domain/models/no_honking_zone.dart';
import '../../../zones/domain/models/saved_zone_bookmark.dart';
import '../../../zones/domain/repositories/saved_zone_repository.dart';
import '../../../zones/domain/repositories/zone_repository.dart';
import '../../domain/models/noise_session.dart';
import '../../domain/repositories/noise_session_repository.dart';

/// Top-level tabs of the user-controlled history view.
enum HistoryTab { measurementSummaries, savedPlaces }

extension HistoryTabX on HistoryTab {
  String get label => switch (this) {
        HistoryTab.measurementSummaries => 'Measurement summaries',
        HistoryTab.savedPlaces => 'Saved places',
      };
}

/// User-controlled history of local measurement summaries and bookmarked
/// no-honking zones.
///
/// Measurement estimates, UTC timestamps, validity and provenance are derived
/// and read-only. Users may add/edit a short personal label, remove the
/// optional coarse ~2.2 km area cell, or delete individual/all summaries (which
/// also removes the corresponding local reward claim). Zone bookmarks persist
/// only a zone ID, optional personal label and UTC save time; zone attribution
/// and rules stay read-only. Raw microphone audio is never saved.
class SessionHistoryScreen extends StatefulWidget {
  const SessionHistoryScreen({
    super.key,
    this.repository,
    this.bookmarkRepository,
    this.zoneRepository,
    this.guideCache,
    this.rewardRepository,
    this.onDataChanged,
    this.onOpenZones,
    this.initialTab = HistoryTab.measurementSummaries,
  });

  final UserDataSessionRepository? repository;
  final SavedZoneRepository? bookmarkRepository;
  final ZoneRepository? zoneRepository;
  final ZoneGuideCache? guideCache;
  final UserDataRewardRepository? rewardRepository;
  final VoidCallback? onDataChanged;
  final VoidCallback? onOpenZones;
  final HistoryTab initialTab;

  @override
  State<SessionHistoryScreen> createState() => _SessionHistoryScreenState();
}

class _SessionHistoryScreenState extends State<SessionHistoryScreen> {
  late HistoryTab _tab = widget.initialTab;
  List<NoiseSession> _sessions = const [];
  List<SavedZoneBookmark> _bookmarks = const [];
  List<NoHonkingZone> _zones = const [];
  bool _loading = true;
  String? _sessionError;
  String? _bookmarkError;
  String? _actionError;
  String? _zoneGuideError;
  String? _zoneGuideCachedLabel;
  int _loadGeneration = 0;

  UserDataSessionRepository get _repository =>
      widget.repository ?? context.read<AppDependencies>().sessionRepository;

  SavedZoneRepository get _bookmarkRepository =>
      widget.bookmarkRepository ??
      context.read<AppDependencies>().savedZoneRepository;

  ZoneRepository get _zoneRepository =>
      widget.zoneRepository ?? context.read<AppDependencies>().zoneRepository;

  ZoneGuideCache? get _guideCache {
    final injected = widget.guideCache;
    if (injected != null) return injected;
    try {
      return context.read<AppDependencies>().zoneGuideCache;
    } catch (_) {
      // Standalone widget previews/tests may omit the composition root.
      return null;
    }
  }

  UserDataRewardRepository? get _rewardRepository =>
      widget.rewardRepository ?? context.read<AppDependencies>().rewardRepository;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _actionError = null;
    });
    String? sessionsError;
    String? bookmarksError;
    String? zoneGuideError;
    String? zoneGuideCachedLabel;
    List<NoiseSession> sessions = const [];
    List<SavedZoneBookmark> bookmarks = const [];
    List<NoHonkingZone> zones = const [];

    try {
      sessions = await _repository.getRecentSessions(limit: 100);
    } catch (error) {
      sessionsError =
          ErrorMessaging.dataLoad('measurement summaries', error);
    }
    try {
      bookmarks = await _bookmarkRepository.listBookmarks();
    } catch (error) {
      bookmarksError = ErrorMessaging.dataLoad('saved places', error);
    }
    try {
      zones = await _zoneRepository.listZones();
    } catch (error) {
      zoneGuideError = ErrorMessaging.dataLoad('zone guide details', error);
      final cache = _guideCache;
      if (cache != null) {
        try {
          final cached = await cache.read();
          if (cached != null) {
            zones = cached.zones;
            zoneGuideCachedLabel = cached.lastUpdatedLabel;
          }
        } catch (_) {
          zoneGuideCachedLabel = null;
        }
      }
    }
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      _sessions = sessions;
      _bookmarks = bookmarks;
      _zones = zones;
      _sessionError = sessionsError;
      _bookmarkError = bookmarksError;
      _zoneGuideError = zoneGuideError;
      _zoneGuideCachedLabel = zoneGuideCachedLabel;
      _loading = false;
    });
    if (zoneGuideError == null) {
      final cache = _guideCache;
      if (cache != null) {
        try {
          await cache.write(zones);
        } catch (_) {
          // Best-effort cache only.
        }
      }
    }
  }

  void _selectTab(HistoryTab tab) {
    if (tab == _tab) return;
    setState(() => _tab = tab);
  }

  Future<void> _runUserAction(Future<void> Function() action) async {
    try {
      await action();
      await _load();
      widget.onDataChanged?.call();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _actionError = ErrorMessaging.localWrite('Updating local data', error);
        _loading = false;
      });
    }
  }

  Future<void> _editSession(NoiseSession session) async {
    final result = await showDialog<_SessionEdit>(
      context: context,
      builder: (context) => _SessionEditDialog(session: session),
    );
    if (result == null) return;
    await _runUserAction(
      () => _repository.updateSession(
        session.id,
        label: result.label,
        clearLabel: result.clearLabel,
        clearAreaCell: result.clearAreaCell,
      ),
    );
  }

  Future<void> _confirmDeleteSession(NoiseSession session) async {
    final confirmed = await _confirm(
      title: 'Delete measurement summary?',
      message: 'This permanently removes the numeric estimates, UTC timestamps, '
          'optional personal label and optional broad area cell for this '
          'session, plus its local reward claim. No raw audio was ever saved.',
      confirmLabel: 'Delete',
    );
    if (confirmed != true) return;
    await _runUserAction(() async {
      await _repository.deleteSession(session.id);
      await _rewardRepository?.deleteClaimForSession(session.id);
    });
  }

  Future<void> _confirmDeleteAllSessions() async {
    final confirmed = await _confirm(
      title: 'Delete all measurement summaries?',
      message: 'This permanently removes all ${_sessions.length} local session '
          'summaries and their reward claims. Aggregated areas recompute from '
          'remaining sessions. No raw audio was ever saved.',
      confirmLabel: 'Delete all',
    );
    if (confirmed != true || !mounted) return;
    final sessions = List<NoiseSession>.from(_sessions);
    await _runUserAction(() async {
      for (final session in sessions) {
        await _repository.deleteSession(session.id);
        await _rewardRepository?.deleteClaimForSession(session.id);
      }
    });
  }

  Future<void> _editBookmarkLabel(SavedZoneBookmark bookmark) async {
    final label = await showDialog<String>(
      context: context,
      builder: (context) => _BookmarkLabelDialog(bookmark: bookmark),
    );
    if (label == null) return;
    final text = label.trim();
    await _runUserAction(
      () => _bookmarkRepository.saveBookmark(
        bookmark.copyWith(
          label: text.isEmpty ? null : text,
          clearLabel: text.isEmpty,
        ),
      ),
    );
  }

  Future<void> _confirmRemoveBookmark(SavedZoneBookmark bookmark) async {
    final confirmed = await _confirm(
      title: 'Remove saved place?',
      message: 'This removes only your bookmark and personal label. The '
          'underlying zone entry is not deleted.',
      confirmLabel: 'Remove',
    );
    if (confirmed != true) return;
    await _runUserAction(
      () => _bookmarkRepository.deleteBookmark(bookmark.zoneId),
    );
  }

  Future<void> _confirmClearBookmarks() async {
    final confirmed = await _confirm(
      title: 'Clear all saved places?',
      message: 'This removes all ${_bookmarks.length} bookmarks and personal '
          'labels from this device. Underlying zone entries are not deleted.',
      confirmLabel: 'Clear all',
    );
    if (confirmed != true) return;
    await _runUserAction(_bookmarkRepository.deleteAll);
  }

  Future<bool?> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
  }) =>
      showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(confirmLabel),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.screenPadding),
      children: [
        const SectionHeader(
          title: 'Session history',
          subtitle: 'User-controlled measurement summaries and saved places.',
        ),
        const SizedBox(height: AppSpacing.cardGap),
        const WarningBanner.info(
          title: 'Minimal local data — no audio saved',
          message: AppStrings.historyMinimalDataNotice,
          icon: AppIcons.privacy,
        ),
        if (_actionError != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          WarningBanner.danger(
            title: 'Change not saved',
            message: _actionError!,
            icon: AppIcons.danger,
          ),
        ],
        const SizedBox(height: AppSpacing.cardGap),
        SegmentedButton<HistoryTab>(
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll<Size>(
              Size(120, AppSpacing.minTouchTarget),
            ),
            textStyle: WidgetStatePropertyAll<TextStyle>(
              theme.textTheme.labelLarge!,
            ),
          ),
          segments: const [
            ButtonSegment<HistoryTab>(
              value: HistoryTab.measurementSummaries,
              label: Text('Measurement summaries'),
              icon: Icon(AppIcons.history),
            ),
            ButtonSegment<HistoryTab>(
              value: HistoryTab.savedPlaces,
              label: Text('Saved places'),
              icon: Icon(AppIcons.otherLocation),
            ),
          ],
          selected: <HistoryTab>{_tab},
          onSelectionChanged: (selection) {
            if (selection.isNotEmpty) _selectTab(selection.first);
          },
        ),
        const SizedBox(height: AppSpacing.sectionGap),
        if (_tab == HistoryTab.measurementSummaries)
          _buildSessions(theme)
        else
          _buildSavedPlaces(theme),
      ],
    );
  }

  Widget _buildSessions(ThemeData theme) {
    if (_loading) {
      return const LoadingState(message: 'Loading your sessions…');
    }
    if (_sessionError != null) {
      return Card(
        margin: EdgeInsets.zero,
        child: SizedBox(
          height: 280,
          child: EmptyState(
            icon: AppIcons.danger,
            title: 'Unable to load measurement summaries',
            message: _sessionError!,
            actionLabel: 'Try again',
            onAction: _load,
          ),
        ),
      );
    }
    if (_sessions.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const WarningBanner.info(
            title: AppStrings.demoLabel,
            message: AppStrings.demoNotice,
            icon: AppIcons.info,
          ),
          const SizedBox(height: AppSpacing.cardGap),
          SessionSummaryCard(
            session: DemoSessionContent.demoSession,
            isDemo: true,
            title: 'Demo session',
          ),
          const SizedBox(height: AppSpacing.cardGap),
          const Text(
            'Demo summaries are illustrative only and cannot be edited or '
            'deleted. Your own sessions appear here once you measure noise.',
            style: TextStyle(fontSize: 12),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_sessions.length} saved measurement ${_sessions.length == 1 ? 'summary' : 'summaries'}',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.cardGap),
        for (var i = 0; i < _sessions.length; i++) ...[
          _SessionHistoryCard(
            session: _sessions[i],
            title: _sessions[i].label ?? 'Session ${_sessions.length - i}',
            onEdit: () => _editSession(_sessions[i]),
            onDelete: () => _confirmDeleteSession(_sessions[i]),
          ),
          if (i != _sessions.length - 1)
            const SizedBox(height: AppSpacing.cardGap),
        ],
        const SizedBox(height: AppSpacing.sectionGap),
        SizedBox(
          height: AppSpacing.minTouchTarget,
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _confirmDeleteAllSessions,
            icon: const Icon(AppIcons.delete),
            label: const Text('Delete all measurement summaries'),
          ),
        ),
      ],
    );
  }

  Widget _buildSavedPlaces(ThemeData theme) {
    if (_loading) {
      return const LoadingState(message: 'Loading your saved places…');
    }
    if (_bookmarkError != null) {
      return Card(
        margin: EdgeInsets.zero,
        child: SizedBox(
          height: 280,
          child: EmptyState(
            icon: AppIcons.danger,
            title: 'Unable to load saved places',
            message: _bookmarkError!,
            actionLabel: 'Try again',
            onAction: _load,
          ),
        ),
      );
    }
    final zonesById = <String, NoHonkingZone>{
      for (final zone in _zones) zone.id: zone,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const WarningBanner.info(
          title: 'Bookmarks store minimal data',
          message: AppStrings.savedPlacesNotice,
          icon: AppIcons.privacy,
        ),
        if (_zoneGuideCachedLabel != null && _zoneGuideError != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          CachedDataNotice(
            title: 'Cached zone guide · not live',
            lastUpdatedLabel: _zoneGuideCachedLabel!,
            explanation:
                '${AppStrings.offlineZoneGuideNotice} $_zoneGuideError',
            onRetry: _load,
          ),
        ] else if (_zoneGuideError != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          WarningBanner.warning(
            title: 'Zone guide details unavailable',
            message: '$_zoneGuideError Your saved labels and bookmark times '
                'are still available offline; zone rules are not shown until '
                'the guide loads.',
            icon: AppIcons.warning,
          ),
        ],
        const SizedBox(height: AppSpacing.cardGap),
        if (_bookmarks.isEmpty)
          Card(
            margin: EdgeInsets.zero,
            child: SizedBox(
              height: 240,
              child: EmptyState(
                icon: AppIcons.otherLocation,
                title: 'No saved places yet',
                message: 'Bookmark a no-honking zone from the Zones screen to '
                    'keep a quick local reference. Only the zone reference, an '
                    'optional personal label and the save time are stored.',
                actionLabel: widget.onOpenZones != null
                    ? 'Browse no-honking zones'
                    : null,
                onAction: widget.onOpenZones,
              ),
            ),
          )
        else ...[
          Text(
            '${_bookmarks.length} saved ${_bookmarks.length == 1 ? 'place' : 'places'}',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.cardGap),
          for (var i = 0; i < _bookmarks.length; i++) ...[
            _SavedPlaceCard(
              bookmark: _bookmarks[i],
              zone: zonesById[_bookmarks[i].zoneId],
              isCachedGuide: _zoneGuideCachedLabel != null,
              onEditLabel: () => _editBookmarkLabel(_bookmarks[i]),
              onRemove: () => _confirmRemoveBookmark(_bookmarks[i]),
            ),
            if (i != _bookmarks.length - 1)
              const SizedBox(height: AppSpacing.cardGap),
          ],
          const SizedBox(height: AppSpacing.sectionGap),
          SizedBox(
            height: AppSpacing.minTouchTarget,
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _confirmClearBookmarks,
              icon: const Icon(AppIcons.delete),
              label: const Text('Clear all saved places'),
            ),
          ),
        ],
      ],
    );
  }
}

class _SessionEdit {
  const _SessionEdit({
    required this.label,
    required this.clearLabel,
    required this.clearAreaCell,
  });

  final String? label;
  final bool clearLabel;
  final bool clearAreaCell;
}

class _SessionEditDialog extends StatefulWidget {
  const _SessionEditDialog({required this.session});

  final NoiseSession session;

  @override
  State<_SessionEditDialog> createState() => _SessionEditDialogState();
}

class _SessionEditDialogState extends State<_SessionEditDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.session.label ?? '');
  late bool _keepAreaCell = widget.session.areaCellId != null;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Edit measurement summary'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Estimated levels, UTC timestamps and validity are derived and '
              'cannot be edited.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _controller,
              maxLength: ModelValidation.maxPersonalLabelLength,
              decoration: const InputDecoration(
                labelText: 'Personal label (optional)',
                border: OutlineInputBorder(),
                helperText: 'A short note to recognise this summary locally.',
              ),
            ),
            if (widget.session.areaCellId != null) ...[
              const SizedBox(height: AppSpacing.xs),
              SwitchListTile(
                value: _keepAreaCell,
                onChanged: (value) => setState(() => _keepAreaCell = value),
                title: const Text('Keep broad ~2.2 km area cell'),
                subtitle: Text('Cell ${widget.session.areaCellId} · turn off to '
                    'remove this area tag from the summary'),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final text = _controller.text.trim();
            Navigator.pop(
              context,
              _SessionEdit(
                label: text.isEmpty ? null : text,
                clearLabel: text.isEmpty,
                clearAreaCell: !_keepAreaCell,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _BookmarkLabelDialog extends StatefulWidget {
  const _BookmarkLabelDialog({required this.bookmark});

  final SavedZoneBookmark bookmark;

  @override
  State<_BookmarkLabelDialog> createState() => _BookmarkLabelDialogState();
}

class _BookmarkLabelDialogState extends State<_BookmarkLabelDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.bookmark.label ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Edit saved place label'),
        content: TextField(
          controller: _controller,
          maxLength: ModelValidation.maxPersonalLabelLength,
          decoration: const InputDecoration(
            labelText: 'Personal label (optional)',
            border: OutlineInputBorder(),
            helperText: 'Zone rules, sources and status stay read-only.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _controller.text),
            child: const Text('Save'),
          ),
        ],
      );
}

class _SessionHistoryCard extends StatelessWidget {
  const _SessionHistoryCard({
    required this.session,
    required this.title,
    required this.onEdit,
    required this.onDelete,
  });

  final NoiseSession session;
  final String title;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SessionSummaryCard(session: session, title: title),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: AppSpacing.minTouchTarget,
                child: OutlinedButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(AppIcons.settings),
                  label: const Text('Edit label / area'),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: SizedBox(
                height: AppSpacing.minTouchTarget,
                child: OutlinedButton.icon(
                  onPressed: onDelete,
                  icon: const Icon(AppIcons.delete),
                  label: const Text('Delete'),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          'Only the personal label and optional broad area cell are editable. '
          'Numeric estimates and timestamps are derived and read-only.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _SavedPlaceCard extends StatelessWidget {
  const _SavedPlaceCard({
    required this.bookmark,
    required this.zone,
    required this.onEditLabel,
    required this.onRemove,
    this.isCachedGuide = false,
  });

  final SavedZoneBookmark bookmark;
  final NoHonkingZone? zone;
  final bool isCachedGuide;
  final VoidCallback onEditLabel;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final displayTitle = bookmark.label ?? zone?.name ?? 'Saved zone';
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(AppIcons.otherLocation,
                    color: theme.colorScheme.primary),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    displayTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (zone?.isDemonstration ?? false) ...[
                  const SizedBox(width: AppSpacing.xs),
                  const StatusChip(
                    label: AppStrings.demoLabel,
                    kind: StatusKind.pending,
                  ),
                ],
                if (isCachedGuide && zone != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  const StatusChip(
                    label: 'Cached',
                    kind: StatusKind.info,
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Bookmarked ${_formatUtc(bookmark.savedAt)} UTC · '
              '${zone == null ? 'Saved zone no longer available' : 'Reference only — no coordinates copied'}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (zone != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  StatusChip(
                    label: zone!.category.label,
                    kind: StatusKind.info,
                  ),
                  StatusChip(
                    label: '${zone!.status.name[0].toUpperCase()}${zone!.status.name.substring(1)}',
                    kind: switch (zone!.status) {
                      ZoneStatus.verified => StatusKind.verified,
                      ZoneStatus.pending => StatusKind.pending,
                      ZoneStatus.rejected => StatusKind.rejected,
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${zone!.name} · ${zone!.ruleText}',
                style: theme.textTheme.bodyMedium,
              ),
              Text(
                'Source: ${zone!.source} · '
                'Last updated: ${_formatUtc(zone!.updatedAt)} UTC',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (zone!.isDemonstration)
                Text(
                  'Demonstration entry — not an official no-honking restriction.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: AppSpacing.minTouchTarget,
                    child: OutlinedButton.icon(
                      onPressed: onEditLabel,
                      icon: const Icon(AppIcons.settings),
                      label: const Text('Edit label'),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: SizedBox(
                    height: AppSpacing.minTouchTarget,
                    child: OutlinedButton.icon(
                      onPressed: onRemove,
                      icon: const Icon(AppIcons.delete),
                      label: const Text('Remove'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _formatUtc(DateTime value) {
    final utc = value.toUtc();
    final two = (int n) => n.toString().padLeft(2, '0');
    return '${utc.year}-${two(utc.month)}-${two(utc.day)} '
        '${two(utc.hour)}:${two(utc.minute)}';
  }
}
