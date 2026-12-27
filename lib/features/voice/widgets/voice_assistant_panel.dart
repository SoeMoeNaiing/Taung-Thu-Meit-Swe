import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../models/voice_assistant_turn.dart';
import '../voice_assistant_controller.dart';

class VoiceAssistantPanel extends StatelessWidget {
  const VoiceAssistantPanel({
    super.key,
    required this.isBurmese,
    required this.phase,
    required this.turn,
    required this.errorText,
    required this.onMicTap,
    required this.onQuickPromptTap,
    required this.onSpeakTap,
    this.initProgress = 0.0,
  });

  final bool isBurmese;
  final VoiceAssistantPhase phase;
  final VoiceAssistantTurn? turn;
  final String? errorText;
  final VoidCallback onMicTap;
  final ValueChanged<String> onQuickPromptTap;
  final VoidCallback onSpeakTap;
  final double initProgress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isListening = phase == VoiceAssistantPhase.listening;
    final isSpeaking = phase == VoiceAssistantPhase.speaking;
    final isBusy =
        phase == VoiceAssistantPhase.thinking ||
        phase == VoiceAssistantPhase.initializing;

    final statusLabel = switch (phase) {
      VoiceAssistantPhase.idle =>
        isBurmese
            ? 'မိုက်ခရိုဖုန်းကို နှိပ်ပြီး စကားပြောပါ'
            : 'Tap mic to talk',
      VoiceAssistantPhase.listening =>
        isBurmese
            ? 'နားထောင်နေပါသည်… ရပ်ရန် ထပ်နှိပ်ပါ'
            : 'Listening… tap again to stop',
      VoiceAssistantPhase.thinking =>
        isBurmese ? 'အဖြေ ပြင်ဆင်နေပါသည်…' : 'Preparing answer…',
      VoiceAssistantPhase.speaking =>
        isBurmese ? 'အသံဖြင့် ဖော်ပြနေပါသည်…' : 'Speaking…',
      VoiceAssistantPhase.initializing =>
        isBurmese ? 'အသံအကူအညီ ပြင်ဆင်နေပါသည်…' : 'Preparing voice help…',
    };

    final quickPrompts = isBurmese
        ? const [
            'မိုးရွာနိုင်ခြေ ဘယ်လောက်လဲ',
            'ပိုးမွှားကာကွယ်နည်း ပြောပြပါ',
            'အရွက်ဝါနေလို့ ဘာလုပ်ရမလဲ',
          ]
        : const [
            'What is the rain forecast?',
            'How do I control pests?',
            'Why are my crop leaves yellow?',
          ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.record_voice_over_rounded,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  isBurmese ? 'အသံအကူအညီ' : 'Voice help',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Center(
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: isBusy ? null : onMicTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: isListening ? 88 : 76,
                  height: isListening ? 88 : 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isListening
                        ? theme.colorScheme.error
                        : isSpeaking
                        ? context.appColors.accentInfo
                        : theme.colorScheme.primary,
                  ),
                  child: Icon(
                    isListening
                        ? Icons.stop_rounded
                        : isSpeaking
                        ? Icons.graphic_eq_rounded
                        : Icons.mic_rounded,
                    color: theme.colorScheme.onPrimary,
                    size: 36,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              statusLabel,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            if (phase == VoiceAssistantPhase.initializing &&
                initProgress > 0.0) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: initProgress.clamp(0.0, 1.0)),
              const SizedBox(height: 4),
              Text(
                '${(initProgress * 100).toStringAsFixed(0)}%',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: quickPrompts
                  .map(
                    (prompt) => ActionChip(
                      label: Text(prompt),
                      onPressed: isBusy ? null : () => onQuickPromptTap(prompt),
                    ),
                  )
                  .toList(),
            ),
            if (errorText != null) ...[
              const SizedBox(height: 10),
              Text(
                errorText!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            if (turn != null) ...[
              const Divider(height: 24),
              if (turn!.question.isNotEmpty)
                Text(
                  '${isBurmese ? "မေးခွန်း" : "You"}: ${turn!.question}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (turn!.answer.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  '${isBurmese ? "အဖြေ" : "Answer"}: ${turn!.answer}',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonalIcon(
                    onPressed: onSpeakTap,
                    icon: Icon(
                      isSpeaking
                          ? Icons.stop_circle_outlined
                          : Icons.volume_up_rounded,
                    ),
                    label: Text(
                      isSpeaking
                          ? (isBurmese ? 'ရပ်မည်' : 'Stop')
                          : (isBurmese
                                ? 'အသံဖြင့် နားထောင်မည်'
                                : 'Speak reply'),
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
