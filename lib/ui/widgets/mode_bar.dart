import 'package:flutter/material.dart';
import 'package:weebill_joycon/protocol/weebill_protocol.dart';
import 'package:weebill_joycon/theme/studio_theme.dart';

/// Quick mode selector bar + Recenter and Emergency Stop triggers.
class ModeBar extends StatelessWidget {
  const ModeBar({
    super.key,
    required this.activeMode,
    required this.axisLocked,
    required this.onSelectMode,
    required this.onRecenter,
    required this.onEmergencyStop,
  });

  final WeebillMode activeMode;
  final bool axisLocked;
  final ValueChanged<WeebillMode> onSelectMode;
  final VoidCallback onRecenter;
  final VoidCallback onEmergencyStop;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.tune, color: StudioColors.amber, size: 17),
                const SizedBox(width: 8),
                const Text(
                  'GIMBAL MODE',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    color: StudioColors.textSecondary,
                  ),
                ),
                const Spacer(),
                if (axisLocked)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: StudioColors.red.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: StudioColors.red.withValues(alpha: 0.5),
                      ),
                    ),
                    child: const Text(
                      'AXIS LOCKED',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: StudioColors.red,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: WeebillMode.values.map((mode) {
                final selected = mode == activeMode;
                return ChoiceChip(
                  selected: selected,
                  showCheckmark: false,
                  label: Text('${mode.shortCode} · ${mode.label}'),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? StudioColors.amber
                        : StudioColors.textPrimary,
                  ),
                  selectedColor: StudioColors.amber.withValues(alpha: 0.18),
                  backgroundColor: StudioColors.surfaceElevated,
                  side: BorderSide(
                    color: selected
                        ? StudioColors.amber
                        : StudioColors.borderStrong,
                  ),
                  onSelected: (_) => onSelectMode(mode),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: onRecenter,
                    icon: const Icon(Icons.center_focus_strong, size: 18),
                    label: const Text('Recenter'),
                    style: FilledButton.styleFrom(
                      backgroundColor: StudioColors.cyan.withValues(alpha: 0.16),
                      foregroundColor: StudioColors.cyan,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onEmergencyStop,
                    icon: const Icon(Icons.stop_circle_outlined, size: 18),
                    label: const Text('Stop (Neutral)'),
                    style: FilledButton.styleFrom(
                      backgroundColor: StudioColors.red.withValues(alpha: 0.2),
                      foregroundColor: StudioColors.red,
                      padding: const EdgeInsets.symmetric(vertical: 12),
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
}
