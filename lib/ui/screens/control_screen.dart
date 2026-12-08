import 'package:flutter/material.dart';
import 'package:weebill_joycon/controller/joycon_models.dart';
import 'package:weebill_joycon/services/ble_transport.dart';
import 'package:weebill_joycon/state/app_controller.dart';
import 'package:weebill_joycon/theme/studio_theme.dart';
import 'package:weebill_joycon/ui/widgets/gimbal_hud.dart';
import 'package:weebill_joycon/ui/widgets/joycon_diagram.dart';
import 'package:weebill_joycon/ui/widgets/mode_bar.dart';

/// Main Operator Control Deck combining telemetry, HUD, modes, and Joy-Con view.
class ControlScreen extends StatelessWidget {
  const ControlScreen({
    super.key,
    required this.controller,
    required this.onOpenPathsTab,
    required this.onOpenConnectTab,
  });

  final AppController controller;
  final VoidCallback onOpenPathsTab;
  final VoidCallback onOpenConnectTab;

  @override
  Widget build(BuildContext context) {
    final config = controller.joyConConfig;
    final (rotX, rotY) = controller.rotatedStick;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _StatusHeader(
          controller: controller,
          onOpenConnectTab: onOpenConnectTab,
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 820;
            final hudWidget = GimbalHud(
              output: controller.currentOutput,
              panDeg: controller.panDeg,
              tiltDeg: controller.tiltDeg,
              rollDeg: controller.rollDeg,
              deadzone: config.deadzone,
              onTouchStick: controller.setTouchStick,
              onTouchRoll: controller.setTouchRoll,
            );
            final modeWidget = ModeBar(
              activeMode: controller.activeMode,
              axisLocked: controller.axisLocked,
              onSelectMode: controller.setGimbalMode,
              onRecenter: controller.recenterGimbal,
              onEmergencyStop: controller.emergencyStop,
            );
            final joyConWidget = JoyConDiagram(
              config: config,
              stickX: rotX,
              stickY: rotY,
              pressedButtons: controller.pressedButtons,
              pressedRawKeys: controller.pressedRawKeys,
              isRollModifierActive:
                  controller.currentOutput.isRollModifierActive,
            );
            final speedCard = _SpeedTierCard(
              currentTier: config.baseSpeedTier,
              onSelectTier: controller.setBaseSpeedTier,
              onRotateStick: controller.rotateStickNext,
              rotationLabel: config.stickRotation.label,
            );
            final motionCard = _QuickMotionCard(
              controller: controller,
              onOpenPathsTab: onOpenPathsTab,
            );

            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 6,
                    child: Column(
                      children: [
                        hudWidget,
                        const SizedBox(height: 14),
                        modeWidget,
                        const SizedBox(height: 14),
                        motionCard,
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 5,
                    child: Column(
                      children: [
                        joyConWidget,
                        const SizedBox(height: 14),
                        speedCard,
                      ],
                    ),
                  ),
                ],
              );
            }

            return Column(
              children: [
                hudWidget,
                const SizedBox(height: 14),
                motionCard,
                const SizedBox(height: 14),
                modeWidget,
                const SizedBox(height: 14),
                speedCard,
                const SizedBox(height: 14),
                joyConWidget,
              ],
            );
          },
        ),
      ],
    );
  }
}

class _StatusHeader extends StatelessWidget {
  const _StatusHeader({
    required this.controller,
    required this.onOpenConnectTab,
  });

  final AppController controller;
  final VoidCallback onOpenConnectTab;

  @override
  Widget build(BuildContext context) {
    final bleConnected = controller.isBleConnected;
    final bleConnecting =
        controller.bleStatus == BleConnectionStatus.connecting;
    final gp = controller.activeGamepad;

    final bleColor = bleConnected
        ? (controller.simulationMode ? StudioColors.cyan : StudioColors.green)
        : (bleConnecting ? StudioColors.amber : StudioColors.textSecondary);

    final bleTitle = bleConnected
        ? (controller.connectedGimbalName ?? 'Weebill-S')
        : (bleConnecting ? 'Connecting...' : 'Gimbal Disconnected');

    final bleDetails = <String>[];
    if (controller.simulationMode && bleConnected) {
      bleDetails.add('SIM');
    }
    if (controller.batteryPercent != null) {
      bleDetails.add('${controller.batteryPercent!.round()}%');
    }
    if (controller.softwareVersion != null) {
      bleDetails.add('FW ${controller.softwareVersion!.toStringAsFixed(2)}');
    }

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        InkWell(
          onTap: onOpenConnectTab,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: StudioColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: bleConnected
                    ? bleColor.withValues(alpha: 0.6)
                    : StudioColors.border,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  bleConnected
                      ? Icons.bluetooth_connected
                      : Icons.bluetooth_disabled,
                  size: 17,
                  color: bleColor,
                ),
                const SizedBox(width: 8),
                Text(
                  bleTitle,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (bleDetails.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(
                    bleDetails.join(' · '),
                    style: TextStyle(
                      fontSize: 12,
                      color: bleColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (!bleConnected) ...[
                  const SizedBox(width: 8),
                  const Text(
                    'Tap to pair',
                    style: TextStyle(
                      fontSize: 11,
                      color: StudioColors.amber,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        InkWell(
          onTap: onOpenConnectTab,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: StudioColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: gp != null
                    ? StudioColors.amber.withValues(alpha: 0.55)
                    : StudioColors.border,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.gamepad_outlined,
                  size: 17,
                  color: gp != null
                      ? StudioColors.amber
                      : StudioColors.textSecondary,
                ),
                const SizedBox(width: 8),
                Text(
                  gp != null
                      ? '${gp.name} (${controller.joyConConfig.side == JoyConSide.left ? 'L' : 'R'})'
                      : 'No Joy-Con · Touch Pad Ready',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!bleConnected)
          OutlinedButton.icon(
            onPressed: controller.connectDemoGimbal,
            icon: const Icon(Icons.play_arrow, size: 17),
            label: const Text('Try Demo Simulator'),
            style: OutlinedButton.styleFrom(
              foregroundColor: StudioColors.cyan,
              side: BorderSide(
                color: StudioColors.cyan.withValues(alpha: 0.5),
              ),
            ),
          ),
      ],
    );
  }
}

class _SpeedTierCard extends StatelessWidget {
  const _SpeedTierCard({
    required this.currentTier,
    required this.onSelectTier,
    required this.onRotateStick,
    required this.rotationLabel,
  });

  final SpeedTier currentTier;
  final ValueChanged<SpeedTier> onSelectTier;
  final VoidCallback onRotateStick;
  final String rotationLabel;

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
                const Icon(Icons.speed, color: StudioColors.amber, size: 17),
                const SizedBox(width: 8),
                const Text(
                  'SPEED TIER & ORIENTATION',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    color: StudioColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SegmentedButton<SpeedTier>(
              segments: SpeedTier.values
                  .map(
                    (tier) => ButtonSegment<SpeedTier>(
                      value: tier,
                      label: Text(tier.label),
                    ),
                  )
                  .toList(),
              selected: <SpeedTier>{currentTier},
              onSelectionChanged: (set) => onSelectTier(set.first),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onRotateStick,
              icon: const Icon(Icons.rotate_90_degrees_cw, size: 17),
              label: Text('Stick Orientation: $rotationLabel'),
              style: OutlinedButton.styleFrom(
                foregroundColor: StudioColors.textPrimary,
                side: const BorderSide(color: StudioColors.borderStrong),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickMotionCard extends StatelessWidget {
  const _QuickMotionCard({
    required this.controller,
    required this.onOpenPathsTab,
  });

  final AppController controller;
  final VoidCallback onOpenPathsTab;

  @override
  Widget build(BuildContext context) {
    final activeProgram = controller.selectedProgram;
    final isRecording = controller.isRecordingPath;
    final isPlaying = controller.isMotionPlaying;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.route, color: StudioColors.cyan, size: 17),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    activeProgram != null
                        ? 'MOTION PATH · ${activeProgram.name}'
                        : 'MOTION PATHS & KEYFRAMES',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: StudioColors.textSecondary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onOpenPathsTab,
                  child: const Text('Open Paths'),
                ),
              ],
            ),
            if (isPlaying) ...[
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: controller.playbackProgress.clamp(0.0, 1.0),
                minHeight: 5,
                borderRadius: BorderRadius.circular(3),
                backgroundColor: StudioColors.surfaceElevated,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  StudioColors.green,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () async {
                    final kf = await controller.captureKeyframeToSelected();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Captured keyframe "${kf.label}"'),
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  },
                  icon: const Icon(Icons.add_location_alt_outlined, size: 17),
                  label: const Text('+ Keyframe'),
                ),
                FilledButton.tonalIcon(
                  onPressed: isRecording
                      ? controller.stopPathRecording
                      : controller.startPathRecording,
                  icon: Icon(
                    isRecording
                        ? Icons.stop
                        : Icons.fiber_manual_record_outlined,
                    size: 17,
                  ),
                  label: Text(
                    isRecording
                        ? 'STOP REC (${(controller.recordingElapsed.inMilliseconds / 1000.0).toStringAsFixed(1)}s)'
                        : 'REC Path',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: isRecording
                        ? StudioColors.red
                        : StudioColors.red.withValues(alpha: 0.16),
                    foregroundColor:
                        isRecording ? Colors.white : StudioColors.red,
                  ),
                ),
                FilledButton.icon(
                  onPressed: activeProgram != null && activeProgram.isPlayable
                      ? () => isPlaying
                          ? controller.stopMotionPlayback()
                          : controller.startMotionPlayback()
                      : null,
                  icon: Icon(
                    isPlaying ? Icons.stop : Icons.play_arrow,
                    size: 18,
                  ),
                  label: Text(isPlaying ? 'Stop' : 'Play'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
