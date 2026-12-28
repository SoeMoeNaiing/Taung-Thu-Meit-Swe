import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/i18n/l10n_ext.dart';
import '../../core/services/disease/scan_session_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/farm_ui_kit.dart';

String scanStageTitle(ScanSessionStatus status, {required bool my}) {
  switch (status) {
    case ScanSessionStatus.analyzing:
      return my ? 'ဓာတ်ပုံကို စဉ်းစားနေသည်…' : 'Thinking about your photo…';
    case ScanSessionStatus.knowledge:
      return my
          ? 'အသိပညာစာကြည့်တိုက် အကြံပြုချက်များ စစ်ဆေးနေသည်…'
          : 'Checking knowledge-base guidance…';
    case ScanSessionStatus.suggestions:
      return my
          ? 'အနီးနားဆိုင်များရှိ ပစ္စည်းများကို ရှာနေသည်…'
          : 'Finding products in nearby shops…';
    case ScanSessionStatus.completed:
      return my ? 'သီးနှံစစ်ဆေးမှု ပြီးဆုံးပါပြီ' : 'Crop check complete';
    case ScanSessionStatus.failed:
      return my ? 'သီးနှံစစ်ဆေးမှု မပြီးဆုံးပါ' : 'Crop check could not finish';
    case ScanSessionStatus.idle:
      return my ? 'သီးနှံစစ်ဆေးမှု' : 'Crop check';
  }
}

String scanStageSubtitle(ScanSessionStatus status, {required bool my}) {
  switch (status) {
    case ScanSessionStatus.analyzing:
      return my
          ? 'အရွက်အရောင်၊ အစက်နှင့် ပုံသဏ္ဍာန်ကို စစ်ဆေးနေသည်။'
          : 'Checking leaf color, spots and shape.';
    case ScanSessionStatus.knowledge:
      return my
          ? 'ရလဒ်နှင့် ကိုက်ညီသော ထုတ်ဝေထားသည့် သီးနှံအကြံပြုချက်များကို နှိုင်းယှဉ်နေသည်။'
          : 'Matching your result with published crop advice.';
    case ScanSessionStatus.suggestions:
      return my
          ? 'ဤရောဂါအတွက် ဆိုင်လက်ကျန်ပစ္စည်းများကို စစ်ဆေးနေသည်။'
          : 'Checking real shop stock for this diagnosis.';
    case ScanSessionStatus.completed:
      return my
          ? 'ရလဒ်နှင့် အကြံပြုချက်များ အသင့်ဖြစ်ပါပြီ။'
          : 'Your result and advice are ready.';
    case ScanSessionStatus.failed:
      return my
          ? 'ခဏစောင့်ပြီး ထပ်စမ်းကြည့်နိုင်ပါသည်။'
          : 'Wait a moment and try again.';
    case ScanSessionStatus.idle:
      return '';
  }
}

double scanStageProgress(ScanSessionStatus status) {
  switch (status) {
    case ScanSessionStatus.analyzing:
      return 0.35;
    case ScanSessionStatus.knowledge:
      return 0.65;
    case ScanSessionStatus.suggestions:
      return 0.85;
    case ScanSessionStatus.completed:
      return 1;
    case ScanSessionStatus.failed:
    case ScanSessionStatus.idle:
      return 0;
  }
}

String formatScanElapsed(Duration elapsed) {
  final totalSeconds = elapsed.inSeconds < 0 ? 0 : elapsed.inSeconds;
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  return '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}';
}

/// Staged progress for a crop analysis session. The timer recomputes from the
/// session start timestamp so it stays accurate after the app is backgrounded.
class ScanProgressCard extends StatefulWidget {
  const ScanProgressCard({
    super.key,
    required this.state,
    this.onView,
    this.showLeaveNote = false,
    this.compact = false,
    this.keyPrefix = 'scan_progress',
  });

  final ScanSessionState state;
  final VoidCallback? onView;
  final bool showLeaveNote;
  final bool compact;
  final String keyPrefix;

  @override
  State<ScanProgressCard> createState() => _ScanProgressCardState();
}

class _ScanProgressCardState extends State<ScanProgressCard> {
  Timer? _ticker;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _startTicker();
  }

  @override
  void didUpdateWidget(covariant ScanProgressCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.startedAt != widget.state.startedAt) {
      _now = DateTime.now();
      _startTicker();
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Duration get _elapsed {
    final startedAt = widget.state.startedAt;
    if (startedAt == null) return Duration.zero;
    final elapsed = _now.difference(startedAt);
    return elapsed.isNegative ? Duration.zero : elapsed;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final theme = Theme.of(context);
    final my = context.isMyanmar;
    final state = widget.state;
    final stageTitle = scanStageTitle(state.status, my: my);
    final stageSubtitle = scanStageSubtitle(state.status, my: my);
    final progress = scanStageProgress(state.status);

    return FarmCard(
      padding: EdgeInsets.all(widget.compact ? 12 : 14),
      color: colors.leafMist50,
      borderColor: colors.brandStrong.withValues(alpha: 0.24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 40,
                height: 40,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 40,
                      height: 40,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 3.5,
                        backgroundColor: colors.brandTint,
                        color: colors.brandStrong,
                      ),
                    ),
                    Icon(
                      Icons.eco_rounded,
                      size: 17,
                      color: colors.brandStrong,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            stageTitle,
                            key: ValueKey('${widget.keyPrefix}_stage'),
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: colors.textMain,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colors.bgSurface,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: colors.borderSubtle),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 13,
                                color: colors.textMuted,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                formatScanElapsed(_elapsed),
                                key: ValueKey('${widget.keyPrefix}_elapsed'),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.textMain,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (stageSubtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        stageSubtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.textMuted,
                          height: 1.4,
                        ),
                      ),
                    ],
                    if (widget.showLeaveNote) ...[
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.info_outline_rounded,
                              size: 15,
                              color: colors.brandStrong,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              context.tr(
                                'You can leave this screen — checking keeps running in the background.',
                                'ဤစာမျက်နှာမှ ထွက်သွားနိုင်ပါသည် — စစ်ဆေးမှုသည် နောက်ခံတွင် ဆက်လက်လုပ်ဆောင်နေပါမည်။',
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.brandStrong,
                                fontWeight: FontWeight.w600,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (widget.onView != null) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FarmActionButton(
                          buttonKey: ValueKey(
                            '${widget.keyPrefix}_view_button',
                          ),
                          label: context.tr('View', 'ကြည့်ရန်'),
                          icon: Icons.arrow_forward_rounded,
                          variant: FarmButtonVariant.soft,
                          expand: false,
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          labelStyle: const TextStyle(fontSize: 13.5),
                          onPressed: widget.onView,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
