import 'package:flutter/material.dart';
import 'package:weebill_joycon/controller/joycon_models.dart';
import 'package:weebill_joycon/motion/speed_curve.dart';
import 'package:weebill_joycon/protocol/weebill_protocol.dart';
import 'package:weebill_joycon/state/app_controller.dart';
import 'package:weebill_joycon/theme/studio_theme.dart';
import 'package:weebill_joycon/ui/widgets/bezier_curve_editor.dart';

/// Stick curve tuning, interactive Joy-Con button remapping, and protocol diagnostics.
class MappingScreen extends StatelessWidget {
  const MappingScreen({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _TuningCard(controller: controller),
        const SizedBox(height: 16),
        _RemappingCard(controller: controller),
        const SizedBox(height: 16),
        _ProtocolDiagnosticsCard(controller: controller),
      ],
    );
  }
}

class _TuningCard extends StatelessWidget {
  const _TuningCard({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final config = controller.joyConConfig;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.tune, color: StudioColors.amber),
                SizedBox(width: 8),
                Text(
                  'STICK & SPEED TUNING',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _LabeledSlider(
              label: 'Deadzone',
              valueLabel: '${(config.deadzone * 100).round()}%',
              value: config.deadzone,
              min: 0.02,
              max: 0.35,
              onChanged: (v) =>
                  controller.updateJoyConConfig(config.copyWith(deadzone: v)),
            ),
            const SizedBox(height: 6),
            const Text(
              'Stick Response Curve Mode',
              style: TextStyle(fontSize: 12, color: StudioColors.textSecondary),
            ),
            const SizedBox(height: 6),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment<bool>(
                  value: false,
                  label: Text('Expo Slider'),
                ),
                ButtonSegment<bool>(
                  value: true,
                  label: Text('Bézier Speed Curve'),
                ),
              ],
              selected: <bool>{config.stickSpeedCurve != null},
              onSelectionChanged: (set) {
                if (set.first) {
                  controller.updateJoyConConfig(
                    config.copyWith(
                      stickSpeedCurve: SpeedCurve.stickPresets[1].curve,
                    ),
                  );
                } else {
                  controller.updateJoyConConfig(
                    config.copyWith(clearStickSpeedCurve: true),
                  );
                }
              },
            ),
            const SizedBox(height: 10),
            if (config.stickSpeedCurve == null)
              _LabeledSlider(
                label: 'Response Curve (Expo)',
                valueLabel: config.responseCurve.toStringAsFixed(2),
                value: config.responseCurve,
                min: 1.0,
                max: 3.0,
                onChanged: (v) => controller.updateJoyConConfig(
                  config.copyWith(responseCurve: v),
                ),
              )
            else ...[
              BezierCurveEditor(
                curve: config.stickSpeedCurve!,
                allowOvershoot: false,
                showSpeedOverlay: false,
                presetChoices: SpeedCurve.stickPresets,
                liveInputX: controller.liveStickMagnitude,
                onChanged: (updated) => controller.updateJoyConConfig(
                  config.copyWith(stickSpeedCurve: updated),
                ),
              ),
              const SizedBox(height: 8),
            ],
            _LabeledSlider(
              label: 'Precision Tier Speed',
              valueLabel: '${(config.precisionScale * 100).round()}%',
              value: config.precisionScale,
              min: 0.10,
              max: 0.70,
              onChanged: (v) => controller.updateJoyConConfig(
                config.copyWith(precisionScale: v),
              ),
            ),
            _LabeledSlider(
              label: 'Normal Tier Speed',
              valueLabel: '${(config.normalScale * 100).round()}%',
              value: config.normalScale,
              min: 0.30,
              max: 1.00,
              onChanged: (v) => controller.updateJoyConConfig(
                config.copyWith(normalScale: v),
              ),
            ),
            _LabeledSlider(
              label: 'Fast Tier Speed',
              valueLabel: '${(config.fastScale * 100).round()}%',
              value: config.fastScale,
              min: 0.50,
              max: 1.00,
              onChanged: (v) =>
                  controller.updateJoyConConfig(config.copyWith(fastScale: v)),
            ),
            _LabeledSlider(
              label: 'Roll Button Speed',
              valueLabel: '${(config.buttonRollSpeed * 100).round()}%',
              value: config.buttonRollSpeed,
              min: 0.20,
              max: 1.00,
              onChanged: (v) => controller.updateJoyConConfig(
                config.copyWith(buttonRollSpeed: v),
              ),
            ),
            _LabeledSlider(
              label: 'BLE Motion Send Rate',
              valueLabel: '${config.sendRateHz} Hz',
              value: config.sendRateHz.toDouble(),
              min: 10,
              max: 33,
              divisions: 23,
              onChanged: (v) => controller.updateJoyConConfig(
                config.copyWith(sendRateHz: v.round()),
              ),
            ),
            const Divider(),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  selected: config.invertPan,
                  label: const Text('Invert Pan'),
                  onSelected: (v) => controller.updateJoyConConfig(
                    config.copyWith(invertPan: v),
                  ),
                ),
                FilterChip(
                  selected: config.invertTilt,
                  label: const Text('Invert Tilt'),
                  onSelected: (v) => controller.updateJoyConConfig(
                    config.copyWith(invertTilt: v),
                  ),
                ),
                FilterChip(
                  selected: config.invertRoll,
                  label: const Text('Invert Roll'),
                  onSelected: (v) => controller.updateJoyConConfig(
                    config.copyWith(invertRoll: v),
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

class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.divisions,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final int? divisions;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 13)),
            Text(
              valueLabel,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: StudioColors.amber,
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _RemappingCard extends StatelessWidget {
  const _RemappingCard({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final config = controller.joyConConfig;
    final listening = controller.listeningForAction;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.gamepad, color: StudioColors.cyan),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'JOY-CON BUTTON REMAPPING',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () =>
                      controller.resetBindingsToDefaults(JoyConSide.left),
                  child: const Text('Reset Left Defaults'),
                ),
                OutlinedButton(
                  onPressed: () =>
                      controller.resetBindingsToDefaults(JoyConSide.right),
                  child: const Text('Reset Right Defaults'),
                ),
              ],
            ),
            if (listening != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: StudioColors.amber.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: StudioColors.amber),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.fiber_manual_record,
                      color: StudioColors.amber,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Press any Joy-Con button or trigger for "${listening.label}"...',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: controller.cancelBindingCapture,
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            ...GimbalAction.values.map((action) {
              final trigger = config.bindings[action];
              final isListening = listening == action;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: StudioColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isListening
                          ? StudioColors.amber
                          : StudioColors.border,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              action.label,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              trigger != null
                                  ? trigger.labelForSide(config.side)
                                  : 'Unbound',
                              style: TextStyle(
                                fontSize: 12,
                                color: trigger != null
                                    ? StudioColors.cyan
                                    : StudioColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.tonal(
                        onPressed: isListening
                            ? controller.cancelBindingCapture
                            : () => controller.startListeningForBinding(action),
                        child: Text(isListening ? 'Listening...' : 'Remap'),
                      ),
                      if (trigger != null) ...[
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Clear binding',
                          onPressed: () => controller.clearBinding(action),
                          icon: const Icon(
                            Icons.clear,
                            size: 18,
                            color: StudioColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _ProtocolDiagnosticsCard extends StatelessWidget {
  const _ProtocolDiagnosticsCard({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final protocol = controller.protocolConfig;
    final logs = controller.packetLog;

    return Card(
      child: ExpansionTile(
        title: const Row(
          children: [
            Icon(Icons.terminal, color: StudioColors.amber, size: 19),
            SizedBox(width: 8),
            Text(
              'PROTOCOL QUIRKS & BLE PACKET LOG',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
              ),
            ),
          ],
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Swap Pan / Roll Velocity Opcodes (0x02 ↔ 0x03)'),
            subtitle: const Text(
              'Enable if your Weebill-S firmware maps Pan and Roll opcodes swapped.',
            ),
            value: protocol.swapPanRollOpcodes,
            onChanged: (v) => controller.updateProtocolConfig(
              protocol.copyWith(swapPanRollOpcodes: v),
            ),
          ),
          const SizedBox(height: 8),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Recenter Command Method',
              style: TextStyle(fontSize: 12, color: StudioColors.textSecondary),
            ),
          ),
          const SizedBox(height: 6),
          SegmentedButton<RecenterMethod>(
            segments: const [
              ButtonSegment<RecenterMethod>(
                value: RecenterMethod.centerPointCommand,
                label: Text('0x21 Center Point'),
              ),
              ButtonSegment<RecenterMethod>(
                value: RecenterMethod.zeroAngles,
                label: Text('Set 0° Angles'),
              ),
            ],
            selected: <RecenterMethod>{protocol.recenterMethod},
            onSelectionChanged: (set) => controller.updateProtocolConfig(
              protocol.copyWith(recenterMethod: set.first),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Text(
                'Recent TX/RX Hex Packets',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              TextButton(
                onPressed: controller.clearPacketLog,
                child: const Text('Clear'),
              ),
            ],
          ),
          Container(
            height: 180,
            decoration: BoxDecoration(
              color: StudioColors.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: StudioColors.border),
            ),
            child: logs.isEmpty
                ? const Center(
                    child: Text(
                      'No logged command/telemetry packets yet.',
                      style: TextStyle(
                        fontSize: 12,
                        color: StudioColors.textSecondary,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(8),
                    itemCount: logs.length,
                    itemBuilder: (context, index) {
                      final entry = logs[index];
                      final color =
                          entry.isTx ? StudioColors.amber : StudioColors.cyan;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '${entry.isTx ? 'TX' : 'RX'} [${entry.summary}] ${entry.hex}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: color,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
