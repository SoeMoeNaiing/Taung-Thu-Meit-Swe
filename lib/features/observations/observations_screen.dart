import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import '../../core/flags/feature_flags.dart';
import 'observations_controller.dart';

class ObservationsScreen extends ConsumerStatefulWidget {
  const ObservationsScreen({super.key});

  @override
  ConsumerState<ObservationsScreen> createState() => _ObservationsScreenState();
}

class _ObservationsScreenState extends ConsumerState<ObservationsScreen> {
  final _titleController = TextEditingController();
  final _cropController = TextEditingController();
  final _bodyController = TextEditingController();
  bool _showValidationError = false;

  @override
  void dispose() {
    _titleController.dispose();
    _cropController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _onSave() async {
    final saved = await ref
        .read(observationsControllerProvider.notifier)
        .saveObservation(
          title: _titleController.text,
          cropType: _cropController.text,
          body: _bodyController.text,
        );

    if (!mounted) return;
    if (saved) {
      _titleController.clear();
      _cropController.clear();
      _bodyController.clear();
      setState(() => _showValidationError = false);
    } else {
      setState(() => _showValidationError = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    if (!FeatureFlags.observations) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.observationsTitle)),
        body: Center(child: Text(l10n.featureDisabled)),
      );
    }

    final observationsAsync = ref.watch(userObservationsStreamProvider);
    final saveState = ref.watch(observationsControllerProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.observationsTitle)),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('observation_title_field'),
              controller: _titleController,
              decoration: InputDecoration(labelText: l10n.observationTitleHint),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('observation_crop_field'),
              controller: _cropController,
              decoration: InputDecoration(labelText: l10n.cropTypeHint),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('observation_body_field'),
              controller: _bodyController,
              maxLines: 2,
              decoration: InputDecoration(labelText: l10n.observationBodyHint),
            ),
            if (_showValidationError) ...[
              const SizedBox(height: 6),
              Text(
                l10n.validationRequired,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('save_observation_button'),
              onPressed: saveState.isLoading ? null : _onSave,
              child: Text(l10n.saveObservation),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: observationsAsync.when(
                data: (items) {
                  if (items.isEmpty) {
                    return Center(child: Text(l10n.noObservationsYet));
                  }
                  return ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (context, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return ListTile(
                        title: Text(item.title),
                        subtitle: Text('${item.cropType} — ${item.body}'),
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(child: Text('$err')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
