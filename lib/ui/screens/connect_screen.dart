import 'package:flutter/material.dart';
import 'package:weebill_joycon/controller/joycon_models.dart';
import 'package:weebill_joycon/services/ble_transport.dart';
import 'package:weebill_joycon/state/app_controller.dart';
import 'package:weebill_joycon/theme/studio_theme.dart';

/// Connection & calibration tab for Weebill-S BLE and single Nintendo Switch Joy-Con.
class ConnectScreen extends StatelessWidget {
  const ConnectScreen({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _WeebillScannerCard(controller: controller),
        const SizedBox(height: 16),
        _JoyConSetupCard(controller: controller),
      ],
    );
  }
}

class _WeebillScannerCard extends StatelessWidget {
  const _WeebillScannerCard({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final isScanning = controller.bleStatus == BleConnectionStatus.scanning;
    final isConnected = controller.isBleConnected;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.bluetooth_searching, color: StudioColors.amber),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'WEEBILL-S BLE CONNECTION',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                if (isConnected)
                  FilledButton.tonalIcon(
                    onPressed: controller.disconnectGimbal,
                    icon: const Icon(Icons.link_off, size: 17),
                    label: const Text('Disconnect'),
                    style: FilledButton.styleFrom(
                      backgroundColor: StudioColors.red.withValues(alpha: 0.18),
                      foregroundColor: StudioColors.red,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Virtual Gimbal Simulator Mode'),
              subtitle: const Text(
                'Test Joy-Con controls & telemetry locally without physical hardware.',
              ),
              value: controller.simulationMode,
              onChanged: controller.setSimulationMode,
            ),
            const Divider(),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed:
                      isScanning ? controller.stopScan : controller.startScan,
                  icon: Icon(isScanning ? Icons.stop : Icons.search),
                  label: Text(
                    isScanning
                        ? 'Stop Scan'
                        : (controller.simulationMode
                            ? 'Find Demo Gimbal'
                            : 'Scan for Weebill-S'),
                  ),
                ),
                FilterChip(
                  selected: controller.filterWeebillOnly,
                  label: const Text('Filter 0xFEE9 / Zhiyun only'),
                  onSelected: controller.setFilterWeebillOnly,
                ),
              ],
            ),
            if (controller.bleErrorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: StudioColors.red.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: StudioColors.red.withValues(alpha: 0.5),
                  ),
                ),
                child: Text(
                  controller.bleErrorMessage!,
                  style: const TextStyle(color: StudioColors.red, fontSize: 13),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (controller.discoveredDevices.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  isConnected
                      ? 'Connected to ${controller.connectedGimbalName ?? 'Weebill-S'}.'
                      : 'No BLE devices listed yet. Power on your Weebill-S and tap Scan.',
                  style: const TextStyle(
                    color: StudioColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              )
            else
              ...controller.discoveredDevices.map((device) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: StudioColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: device.looksLikeWeebill
                            ? StudioColors.amber.withValues(alpha: 0.45)
                            : StudioColors.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          device.looksLikeWeebill
                              ? Icons.videocam_outlined
                              : Icons.bluetooth,
                          color: device.looksLikeWeebill
                              ? StudioColors.amber
                              : StudioColors.textSecondary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                device.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${device.deviceId}${device.rssi != null ? ' · ${device.rssi} dBm' : ''}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: StudioColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.tonal(
                          onPressed: () => controller.connectToGimbal(device),
                          child: const Text('Connect'),
                        ),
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

class _JoyConSetupCard extends StatelessWidget {
  const _JoyConSetupCard({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final config = controller.joyConConfig;
    final (rawX, rawY) = controller.unrotatedStick;
    final (rotX, rotY) = controller.rotatedStick;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.sports_esports, color: StudioColors.cyan),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'SINGLE JOY-CON SETUP & CALIBRATION',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: controller.refreshGamepads,
                  icon: const Icon(Icons.refresh, size: 17),
                  label: const Text('Refresh'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (controller.connectedGamepads.isEmpty)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: StudioColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: StudioColors.border),
                ),
                child: const Text(
                  'No Joy-Con or gamepad detected yet. Pair your Left or Right Joy-Con in your OS Bluetooth settings, then press any button or tap Refresh.',
                  style: TextStyle(
                    fontSize: 13,
                    color: StudioColors.textSecondary,
                  ),
                ),
              )
            else
              ...controller.connectedGamepads.map((gp) {
                final selected = gp.id == controller.activeGamepadId;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    onTap: () => controller.selectGamepad(gp.id),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? StudioColors.amber.withValues(alpha: 0.14)
                            : StudioColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected
                              ? StudioColors.amber
                              : StudioColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            selected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            color: selected
                                ? StudioColors.amber
                                : StudioColors.textSecondary,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  gp.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'ID: ${gp.id}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: StudioColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (gp.detectedSide != null)
                            Chip(
                              label: Text(
                                gp.detectedSide == JoyConSide.left
                                    ? 'Left (L)'
                                    : 'Right (R)',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            const SizedBox(height: 12),
            const Text(
              'Active Joy-Con Hand / Layout',
              style: TextStyle(fontSize: 12, color: StudioColors.textSecondary),
            ),
            const SizedBox(height: 6),
            SegmentedButton<JoyConSide>(
              segments: JoyConSide.values
                  .map(
                    (side) => ButtonSegment<JoyConSide>(
                      value: side,
                      label: Text(side.label),
                    ),
                  )
                  .toList(),
              selected: <JoyConSide>{config.side},
              onSelectionChanged: (set) => controller.setJoyConSide(set.first),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: StudioColors.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: StudioColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _MiniStickPreview(
                        x: rotX,
                        y: rotY,
                        label: 'Rotated (${config.stickRotation.label})',
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Stick Orientation Calibration',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Raw: (${rawX.toStringAsFixed(2)}, ${rawY.toStringAsFixed(2)})  →  Gimbal: (${rotX.toStringAsFixed(2)}, ${rotY.toStringAsFixed(2)})',
                              style: const TextStyle(
                                fontSize: 11,
                                color: StudioColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: controller.rotateStickNext,
                                  icon: const Icon(
                                    Icons.rotate_90_degrees_cw,
                                    size: 16,
                                  ),
                                  label: const Text('Rotate 90°'),
                                ),
                                FilledButton.tonalIcon(
                                  onPressed: () {
                                    final applied = controller
                                        .calibrateStickUpFromCurrent();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Stick UP calibrated to ${applied.label}',
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.north, size: 16),
                                  label: const Text('Calibrate UP'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Tip: Hold your single Joy-Con vertically, push the thumbstick straight UP, and tap "Calibrate UP" if Pan/Tilt axes appear rotated by 90° on your OS.',
                    style: TextStyle(
                      fontSize: 11,
                      color: StudioColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                'OS Bluetooth Pairing Guide for Single Joy-Con',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              childrenPadding: EdgeInsets.only(bottom: 8),
              children: [
                _PairingStep(
                  os: '1. Put Joy-Con in Pairing Mode',
                  detail:
                      'Hold the small circular Sync button on the inner rail until the green LEDs flash back and forth.',
                ),
                _PairingStep(
                  os: '2. Pair in System Bluetooth Settings',
                  detail:
                      'macOS / Windows / Linux / iOS / Android: select "Joy-Con (L)" or "Joy-Con (R)" in system Bluetooth settings. (On iOS 16+, Nintendo Joy-Cons are natively supported in Settings → Bluetooth).',
                ),
                _PairingStep(
                  os: '3. Connect Weebill-S Directly Inside This App',
                  detail:
                      'Do NOT pair the Weebill-S in OS Bluetooth settings — scan and connect to it directly in the panel above via BLE (0xFEE9).',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStickPreview extends StatelessWidget {
  const _MiniStickPreview({
    required this.x,
    required this.y,
    required this.label,
  });

  final double x;
  final double y;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: StudioColors.background,
            border: Border.all(color: StudioColors.borderStrong),
          ),
          child: Center(
            child: Transform.translate(
              offset: Offset(x * 16, -y * 16),
              child: Container(
                width: 16,
                height: 16,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: StudioColors.amber,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            color: StudioColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _PairingStep extends StatelessWidget {
  const _PairingStep({required this.os, required this.detail});

  final String os;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.chevron_right, size: 16, color: StudioColors.amber),
          const SizedBox(width: 4),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: const TextStyle(
                  fontSize: 12,
                  color: StudioColors.textSecondary,
                  height: 1.4,
                ),
                children: [
                  TextSpan(
                    text: '$os: ',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: StudioColors.textPrimary,
                    ),
                  ),
                  TextSpan(text: detail),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
