import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import '../../core/flags/feature_flags.dart';
import '../../core/i18n/l10n_ext.dart';
import '../../core/services/database/app_database.dart';
import '../../core/services/disease/scan_history.dart';
import '../../core/services/location/location_provider.dart';
import '../../core/theme/app_theme.dart';
import '../disease/disease_screen.dart';
import 'observations_controller.dart';

enum _RecordFilter { all, scans, notes }

class ObservationsScreen extends ConsumerStatefulWidget {
  const ObservationsScreen({
    super.key,
    this.showAppBar = true,
    this.openComposerOnStart = false,
  });

  final bool showAppBar;
  final bool openComposerOnStart;

  @override
  ConsumerState<ObservationsScreen> createState() => _ObservationsScreenState();
}

class _ObservationsScreenState extends ConsumerState<ObservationsScreen> {
  final _searchController = TextEditingController();
  _RecordFilter _filter = _RecordFilter.all;

  @override
  void initState() {
    super.initState();
    if (widget.openComposerOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openNoteComposer();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(localScansProvider);
    ref.invalidate(cloudScansProvider);
    ref.invalidate(userObservationsStreamProvider);
    await Future.wait([
      ref.read(localScansProvider.future).then<void>((_) {}, onError: (_) {}),
      ref.read(cloudScansProvider.future).then<void>((_) {}, onError: (_) {}),
    ]);
  }

  Future<void> _openNoteComposer() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _NoteComposerSheet(),
    );
    if (!mounted || saved != true) return;
    ref.invalidate(userObservationsStreamProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Field note saved', 'လယ်ကွက် မှတ်စု သိမ်းပြီးပါပြီ'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.appColors;

    if (!FeatureFlags.observations) {
      final disabled = Center(child: Text(l10n.featureDisabled));
      if (!widget.showAppBar) return disabled;
      return Scaffold(
        appBar: AppBar(title: Text(l10n.observationsTitle)),
        body: disabled,
      );
    }

    final local = ref.watch(localScansProvider);
    final remote = ref.watch(cloudScansProvider);
    final notesAsync = ref.watch(userObservationsStreamProvider);
    final notes = notesAsync.value ?? const <Observation>[];
    final scans = combineScans(
      local.asData?.value ?? const [],
      remote.asData?.value ?? const [],
    );
    final hasError = local.hasError || remote.hasError || notesAsync.hasError;
    final loading =
        (local.isLoading && !local.hasValue) ||
        (remote.isLoading && !remote.hasValue) ||
        (notesAsync.isLoading && !notesAsync.hasValue);

    final pendingNotes = notes.where((n) => n.remoteId == null).length;
    final timeline = _buildTimeline(scans, notes);
    final filtered = _filterTimeline(timeline);

    final content = RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _RecordsSummary(
                    scanCount: scans.length,
                    noteCount: notes.length,
                    pendingCount: pendingNotes,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: (_) => setState(() {}),
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: context.tr(
                              'Search records',
                              'မှတ်တမ်း ရှာရန်',
                            ),
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: _searchController.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: context.tr(
                                      'Clear search',
                                      'ရှာဖွေမှု ရှင်းရန်',
                                    ),
                                    icon: const Icon(Icons.close),
                                    onPressed: () =>
                                        setState(_searchController.clear),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          key: const Key('add_note_button'),
                          onPressed: _openNoteComposer,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.edit_note, size: 21),
                          label: Text(context.tr('Add note', 'မှတ်စု ထည့်ရန်')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _filterChip(
                          context,
                          label: context.tr('All', 'အားလုံး'),
                          count: timeline.length,
                          selected: _filter == _RecordFilter.all,
                          onTap: () =>
                              setState(() => _filter = _RecordFilter.all),
                        ),
                        const SizedBox(width: 8),
                        _filterChip(
                          context,
                          label: context.tr('Scans', 'စစ်ဆေးမှုများ'),
                          count: scans.length,
                          selected: _filter == _RecordFilter.scans,
                          onTap: () =>
                              setState(() => _filter = _RecordFilter.scans),
                        ),
                        const SizedBox(width: 8),
                        _filterChip(
                          context,
                          label: context.tr('Field notes', 'မှတ်စုများ'),
                          count: notes.length,
                          selected: _filter == _RecordFilter.notes,
                          onTap: () =>
                              setState(() => _filter = _RecordFilter.notes),
                        ),
                      ],
                    ),
                  ),
                  if (loading) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          Icons.cloud_sync_outlined,
                          size: 16,
                          color: colors.textMuted,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          context.tr(
                            'Loading farm records…',
                            'လယ်ယာမှတ်တမ်းများ ရယူနေသည်…',
                          ),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.textMuted),
                        ),
                      ],
                    ),
                  ],
                  if (hasError) ...[
                    const SizedBox(height: 12),
                    _SyncWarning(
                      message: context.tr(
                        'Some cloud records could not load. Local records are still shown.',
                        'တချို့ အောက်လိုင်းမှတ်တမ်းများ မရနိုင်ပါ။ ဖုန်းထဲရှိမှတ်တမ်းများ ဆက်လက်ပြသနေသည်။',
                      ),
                      onRetry: () {
                        ref.invalidate(localScansProvider);
                        ref.invalidate(cloudScansProvider);
                        ref.invalidate(userObservationsStreamProvider);
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
          if (timeline.isEmpty && !loading)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyRecords(
                onScan: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const DiseaseScreen(),
                  ),
                ),
                onAddNote: _openNoteComposer,
              ),
            )
          else if (filtered.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 30, 24, 40),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.search_off_rounded,
                      size: 44,
                      color: colors.textMuted,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      context.tr(
                        'No records match your search',
                        'ရှာဖွေမှုနှင့် ကိုက်ညီသော မှတ်တမ်း မရှိပါ',
                      ),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: () => setState(() {
                        _searchController.clear();
                        _filter = _RecordFilter.all;
                      }),
                      child: Text(
                        context.tr('Clear filters', 'စစ်ထုတ်မှု ရှင်းမည်'),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
              sliver: SliverList.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final entry = filtered[index];
                  final scan = entry.scan;
                  if (scan != null) {
                    return _ScanCard(scan: scan);
                  }
                  return _NoteCard(note: entry.note!);
                },
              ),
            ),
        ],
      ),
    );

    if (!widget.showAppBar) return content;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.observationsTitle)),
      body: content,
    );
  }

  Widget _filterChip(
    BuildContext context, {
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      label: Text('$label ($count)'),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }

  List<_TimelineItem> _buildTimeline(
    List<ScanRecord> scans,
    List<Observation> notes,
  ) {
    final items = <_TimelineItem>[
      for (final scan in scans) _TimelineItem.scan(scan),
      for (final note in notes) _TimelineItem.note(note),
    ]..sort((a, b) => b.date.compareTo(a.date));
    return items;
  }

  List<_TimelineItem> _filterTimeline(List<_TimelineItem> timeline) {
    final query = _searchController.text.trim().toLowerCase();
    return timeline
        .where((entry) {
          if (_filter == _RecordFilter.scans && entry.scan == null) {
            return false;
          }
          if (_filter == _RecordFilter.notes && entry.note == null) {
            return false;
          }
          if (query.isEmpty) return true;
          final hay = entry.searchText.toLowerCase();
          return hay.contains(query);
        })
        .toList(growable: false);
  }
}

class _TimelineItem {
  _TimelineItem.scan(ScanRecord this.scan) : note = null;
  _TimelineItem.note(Observation this.note) : scan = null;

  final ScanRecord? scan;
  final Observation? note;

  DateTime get date => scan?.result.createdAt ?? note!.createdAt;

  String get searchText {
    final s = scan;
    if (s != null) {
      final r = s.result;
      return [
        r.plant,
        r.disease,
        r.treatment,
        r.prevention,
        ...r.symptoms,
        for (final m in r.medications) '${m.name} ${m.activeIngredient}',
      ].join(' ');
    }
    final n = note!;
    return '${n.title} ${n.cropType} ${n.body}';
  }
}

class _RecordsSummary extends StatelessWidget {
  const _RecordsSummary({
    required this.scanCount,
    required this.noteCount,
    required this.pendingCount,
  });

  final int scanCount;
  final int noteCount;
  final int pendingCount;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.brandPrimary,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.menu_book_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Farm records', 'လယ်ယာမှတ်တမ်း'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      context.tr(
                        'Crop scans and field notes in one place',
                        'သီးနှံစစ်ဆေးမှုနှင့် လယ်ကွက်မှတ်စုများ တစ်နေရာတည်း',
                      ),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _StatPill(
                  label: context.tr('Scans', 'စစ်ဆေးမှု'),
                  value: '$scanCount',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatPill(
                  label: context.tr('Notes', 'မှတ်စု'),
                  value: '$noteCount',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatPill(
                  label: context.tr('Pending', 'စောင့်ဆိုင်း'),
                  value: '$pendingCount',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: Colors.white.withValues(alpha: 0.8)),
          ),
        ],
      ),
    );
  }
}

class _SyncWarning extends StatelessWidget {
  const _SyncWarning({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: colors.accentHarvestTint.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_outlined, size: 18, color: colors.accentHarvest),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.textMain),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: Text(context.tr('Retry', 'ထပ်စမ်းပါ')),
          ),
        ],
      ),
    );
  }
}

class _EmptyRecords extends StatelessWidget {
  const _EmptyRecords({required this.onScan, required this.onAddNote});
  final VoidCallback onScan;
  final VoidCallback onAddNote;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      child: Center(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: colors.brandTint,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.auto_stories_outlined,
                    size: 32,
                    color: colors.brandPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  context.tr('No records yet', 'မှတ်တမ်း မရှိသေးပါ'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  context.tr(
                    'Scan a crop photo or write a field note to build your farm history.',
                    'သီးနှံဓာတ်ပုံ စစ်ဆေးပါ သို့မဟုတ် လယ်ကွက်မှတ်စု ရေးသားပြီး လယ်ယာမှတ်တမ်း စတင်ပါ။',
                  ),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: colors.textMuted),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onAddNote,
                        icon: const Icon(Icons.edit_note, size: 19),
                        label: Text(context.tr('Add note', 'မှတ်စု ထည့်ရန်')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: onScan,
                        icon: const Icon(Icons.biotech, size: 19),
                        label: Text(context.tr('Scan crop', 'သီးနှံစစ်ဆေးရန်')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Scan cards ──────────────────────────────────────────

class _ScanCard extends StatelessWidget {
  const _ScanCard({required this.scan});
  final ScanRecord scan;

  @override
  Widget build(BuildContext context) {
    final result = scan.result;
    final colors = context.appColors;
    final date = result.createdAt.toLocal();
    final material = MaterialLocalizations.of(context);
    final title = result.isHealthy
        ? context.tr('Healthy plant', 'ကျန်းမာသောအပင်')
        : result.disease.isNotEmpty
        ? result.disease
        : context.tr('Scan result', 'စစ်ဆေးမှုရလဒ်');
    final label = [
      if (result.plant.isNotEmpty) result.plant,
      title,
    ].join(' · ');
    final stamp =
        '${material.formatMediumDate(date)} · ${material.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
    final photo = scan.photo;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (context) => _ScanDetailPage(scan: scan, label: label),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox.square(
                  dimension: 76,
                  child: photo != null
                      ? Image.file(
                          photo,
                          fit: BoxFit.cover,
                          cacheWidth: 200,
                          errorBuilder: (_, _, _) => ColoredBox(
                            color: colors.brandTint,
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: colors.brandPrimary,
                            ),
                          ),
                        )
                      : ColoredBox(
                          color: colors.brandTint,
                          child: Icon(
                            Icons.biotech,
                            color: colors.brandPrimary,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: result.isHealthy
                                ? colors.brandTint
                                : Theme.of(context).colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            result.isHealthy
                                ? context.tr('Healthy', 'ကျန်းမာ')
                                : context.tr('Scan', 'စစ်ဆေးမှု'),
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: result.isHealthy
                                      ? colors.brandPrimary
                                      : Theme.of(context).colorScheme.error,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${(result.confidence * 100).round()}%',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: colors.textMuted,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      stamp,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, color: colors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScanDetailPage extends StatelessWidget {
  const _ScanDetailPage({required this.scan, required this.label});
  final ScanRecord scan;
  final String label;

  @override
  Widget build(BuildContext context) {
    final result = scan.result;
    final my = context.isMyanmar;
    final date = result.createdAt.toLocal();
    final material = MaterialLocalizations.of(context);
    final stamp =
        '${material.formatMediumDate(date)} · ${material.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
    final photo = scan.photo;
    return Scaffold(
      appBar: AppBar(title: Text(my ? 'စစ်ဆေးမှုရလဒ်' : 'Scan result')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          if (photo != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.file(
                photo,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  stamp,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: context.appColors.textMuted),
                ),
              ],
            ),
          ),
          DiseaseResultCard(result: result),
        ],
      ),
    );
  }
}

// ─── Note cards ──────────────────────────────────────────

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.note});
  final Observation note;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.appColors;
    final isSynced = note.remoteId != null;
    final date = note.createdAt.toLocal();
    final material = MaterialLocalizations.of(context);
    final stamp =
        '${material.formatMediumDate(date)} · ${material.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: Colors.transparent,
          builder: (_) => _NoteDetailSheet(note: note),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colors.brandTint,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            note.cropType,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: colors.brandPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isSynced
                                ? colors.brandTint
                                : colors.accentHarvestTint,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isSynced
                                    ? Icons.cloud_done_outlined
                                    : Icons.cloud_off_outlined,
                                size: 14,
                                color: isSynced
                                    ? colors.brandPrimary
                                    : colors.accentHarvest,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isSynced ? l10n.badgeSynced : l10n.badgeOffline,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: isSynced
                                          ? colors.brandPrimary
                                          : colors.accentHarvest,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    stamp,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: colors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                note.title,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                '${note.cropType} — ${note.body}',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: colors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoteDetailSheet extends StatelessWidget {
  const _NoteDetailSheet({required this.note});
  final Observation note;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.appColors;
    final isSynced = note.remoteId != null;
    final date = note.createdAt.toLocal();
    final material = MaterialLocalizations.of(context);
    final stamp =
        '${material.formatMediumDate(date)} · ${material.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.brandTint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      note.cropType,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: colors.brandPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: context.tr('Close', 'ပိတ်မည်'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(note.title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                stamp,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.textMuted),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.bgPage,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: colors.borderSubtle),
                ),
                child: Text(
                  note.body,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    isSynced
                        ? Icons.cloud_done_outlined
                        : Icons.cloud_off_outlined,
                    size: 18,
                    color: isSynced
                        ? colors.brandPrimary
                        : colors.accentHarvest,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isSynced ? l10n.badgeSynced : l10n.badgeOffline,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: isSynced
                          ? colors.brandPrimary
                          : colors.accentHarvest,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Add note sheet ──────────────────────────────────────

class _NoteComposerSheet extends ConsumerStatefulWidget {
  const _NoteComposerSheet();

  @override
  ConsumerState<_NoteComposerSheet> createState() => _NoteComposerSheetState();
}

class _NoteComposerSheetState extends ConsumerState<_NoteComposerSheet> {
  final _title = TextEditingController();
  final _crop = TextEditingController();
  final _body = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _crop.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _title.text.trim();
    final crop = _crop.text.trim();
    final body = _body.text.trim();
    if (title.isEmpty || crop.isEmpty || body.isEmpty) {
      setState(
        () => _error = context.tr(
          'Add a title, crop and note before saving.',
          'မသိမ်းမီ ခေါင်းစဉ်၊ သီးနှံနှင့် မှတ်စု ထည့်ပါ။',
        ),
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final location = ref.read(farmLocationControllerProvider).location;
    final saved = await ref
        .read(observationsControllerProvider.notifier)
        .saveObservation(
          title: title,
          body: body,
          cropType: crop,
          lat: location.lat,
          lng: location.lng,
        );
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _error = context.tr(
        'Could not save the note. Please try again.',
        'မှတ်စု မသိမ်းနိုင်ပါ။ ထပ်စမ်းပါ။',
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        decoration: BoxDecoration(
          color: colors.bgSurface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border.all(color: colors.borderSubtle),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: colors.brandTint,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(Icons.edit_note, color: colors.brandPrimary),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        context.tr('New field note', 'လယ်ကွက် မှတ်စုအသစ်'),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('Close', 'ပိတ်မည်'),
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('observation_title_field'),
                  controller: _title,
                  enabled: !_saving,
                  maxLength: 80,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: context.tr('Title', 'ခေါင်းစဉ်'),
                    hintText: context.tr(
                      'e.g. Monsoon paddy check',
                      'ဥပမာ - မိုးသီးနှံ စစ်ဆေးမှု',
                    ),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('observation_crop_field'),
                  controller: _crop,
                  enabled: !_saving,
                  maxLength: 40,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: context.tr('Crop', 'သီးနှံ'),
                    hintText: context.tr('e.g. paddy', 'ဥပမာ - စပါး'),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('observation_body_field'),
                  controller: _body,
                  enabled: !_saving,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 600,
                  decoration: InputDecoration(
                    labelText: context.tr('Note', 'မှတ်စု'),
                    alignLabelWithHint: true,
                    hintText: context.tr(
                      'What did you see in the field?',
                      'လယ်ကွက်တွင် ဘာတွေ့ရသည်ကို ရေးပါ',
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('save_observation_button'),
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(
                    _saving
                        ? context.tr('Saving…', 'သိမ်းနေသည်…')
                        : context.tr('Save note', 'မှတ်စု သိမ်းမည်'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
