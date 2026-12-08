import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:weebill_joycon/motion/motion_models.dart';
import 'package:weebill_joycon/motion/speed_curve.dart';
import 'package:weebill_joycon/state/app_controller.dart';
import 'package:weebill_joycon/theme/studio_theme.dart';
import 'package:weebill_joycon/ui/widgets/bezier_curve_editor.dart';
import 'package:weebill_joycon/ui/widgets/motion_timeline_preview.dart';

/// Motion Paths & Keyframes studio screen for recording, editing, and playback.
class PathsScreen extends StatelessWidget {
  const PathsScreen({super.key, required this.controller});

  final AppController controller;

  String _formatDuration(Duration d) {
    final totalTenths = (d.inMilliseconds / 100).round();
    final mins = totalTenths ~/ 600;
    final secs = (totalTenths % 600) ~/ 10;
    final tenths = totalTenths % 10;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}.$tenths';
  }

  @override
  Widget build(BuildContext context) {
    final program = controller.selectedProgram;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _ProgramLibraryCard(
          controller: controller,
          formatDuration: _formatDuration,
        ),
        const SizedBox(height: 16),
        if (program != null) ...[
          _TransportCard(
            controller: controller,
            program: program,
            formatDuration: _formatDuration,
          ),
          const SizedBox(height: 16),
          if (program.kind == MotionProgramKind.keyframes)
            _KeyframeSequenceCard(controller: controller, program: program)
          else
            _RecordedPathInspectorCard(
              controller: controller,
              program: program,
              formatDuration: _formatDuration,
            ),
        ],
      ],
    );
  }
}

class _ProgramLibraryCard extends StatelessWidget {
  const _ProgramLibraryCard({
    required this.controller,
    required this.formatDuration,
  });

  final AppController controller;
  final String Function(Duration) formatDuration;

  Future<void> _showRenameDialog(
    BuildContext context,
    MotionProgram program,
  ) async {
    final textController = TextEditingController(text: program.name);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Motion Program'),
        content: TextField(
          controller: textController,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Program Name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, textController.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    textController.dispose();
    if (result != null) {
      controller.renameProgram(program.id, result);
    }
  }

  Future<void> _showImportDialog(BuildContext context) async {
    final textController = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Motion Program JSON'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: textController,
            maxLines: 7,
            decoration: const InputDecoration(
              hintText: 'Paste exported MotionProgram JSON...',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, textController.text),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    textController.dispose();
    if (raw == null || raw.trim().isEmpty) return;
    final ok = await controller.importProgramFromJson(raw);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'Imported motion program.' : 'Invalid motion JSON format.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = controller.selectedProgram;
    final isRecording = controller.isRecordingPath;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.route, color: StudioColors.amber, size: 19),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'MOTION LIBRARY',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                if (isRecording)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: StudioColors.red.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: StudioColors.red),
                    ),
                    child: Text(
                      'REC ${formatDuration(controller.recordingElapsed)} · ${controller.recordingSampleCount} pts',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: StudioColors.red,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => controller.createKeyframeProgram(),
                  icon: const Icon(Icons.add_location_alt_outlined, size: 17),
                  label: const Text('New Keyframes'),
                ),
                FilledButton.icon(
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
                    isRecording ? 'Stop Recording' : 'Record Live Path',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: isRecording
                        ? StudioColors.red
                        : StudioColors.red.withValues(alpha: 0.18),
                    foregroundColor:
                        isRecording ? Colors.white : StudioColors.red,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _showImportDialog(context),
                  icon: const Icon(Icons.file_upload_outlined, size: 17),
                  label: const Text('Import JSON'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: controller.programs.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final p = controller.programs[index];
                  final isSelected = p.id == selected?.id;
                  final icon = p.kind == MotionProgramKind.keyframes
                      ? Icons.timeline
                      : Icons.gesture;
                  return ChoiceChip(
                    selected: isSelected,
                    showCheckmark: false,
                    avatar: Icon(
                      icon,
                      size: 16,
                      color: isSelected
                          ? StudioColors.amber
                          : StudioColors.textSecondary,
                    ),
                    label: Text(
                      '${p.name} (${formatDuration(p.effectiveDuration)})',
                    ),
                    selectedColor: StudioColors.amber.withValues(alpha: 0.18),
                    backgroundColor: StudioColors.surfaceElevated,
                    side: BorderSide(
                      color: isSelected
                          ? StudioColors.amber
                          : StudioColors.borderStrong,
                    ),
                    onSelected: (_) => controller.selectProgram(p.id),
                  );
                },
              ),
            ),
            if (selected != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  TextButton.icon(
                    onPressed: () => _showRenameDialog(context, selected),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Rename'),
                  ),
                  TextButton.icon(
                    onPressed: () => controller.duplicateProgram(selected.id),
                    icon: const Icon(Icons.copy_outlined, size: 16),
                    label: const Text('Duplicate'),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final json = controller.exportSelectedProgramJson();
                      await Clipboard.setData(ClipboardData(text: json));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Copied motion program JSON to clipboard.'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.code, size: 16),
                    label: const Text('Copy JSON'),
                  ),
                  TextButton.icon(
                    onPressed: () => controller.deleteProgram(selected.id),
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 16,
                      color: StudioColors.red,
                    ),
                    label: const Text(
                      'Delete',
                      style: TextStyle(color: StudioColors.red),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TransportCard extends StatefulWidget {
  const _TransportCard({
    required this.controller,
    required this.program,
    required this.formatDuration,
  });

  final AppController controller;
  final MotionProgram program;
  final String Function(Duration) formatDuration;

  @override
  State<_TransportCard> createState() => _TransportCardState();
}

class _TransportCardState extends State<_TransportCard> {
  bool _showSpeedProfile = true;

  String _phaseLabel(MotionPlayerPhase phase) {
    if (widget.controller.isRecordingPath) return 'RECORDING';
    return switch (phase) {
      MotionPlayerPhase.idle =>
        widget.program.isPlayable ? 'READY' : 'ADD 2+ POINTS',
      MotionPlayerPhase.movingToStart => 'MOVING TO START',
      MotionPlayerPhase.playing =>
        widget.controller.isPlaybackHolding ? 'HOLDING POSE' : 'PLAYING',
      MotionPlayerPhase.paused => 'PAUSED',
    };
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final program = widget.program;
    final phase = controller.playerPhase;
    final playing = controller.isMotionPlaying;
    final paused = controller.isMotionPaused;
    final total = program.effectiveDuration;
    final elapsed = Duration(
      milliseconds: (controller.playbackElapsedSec * 1000).round(),
    );

    final statusColor = controller.isRecordingPath
        ? StudioColors.red
        : (playing
            ? StudioColors.green
            : (paused ? StudioColors.amber : StudioColors.cyan));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.play_circle_outline,
                  color: StudioColors.amber,
                  size: 19,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    program.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    _phaseLabel(phase),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            MotionTimelinePreview(
              program: program,
              playbackProgress: controller.playbackProgress,
              isPlaying: playing,
              showSpeedProfile: _showSpeedProfile,
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: FilterChip(
                selected: _showSpeedProfile,
                label: const Text(
                  'Speed Envelope',
                  style: TextStyle(fontSize: 11),
                ),
                onSelected: (v) => setState(() => _showSpeedProfile = v),
              ),
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: controller.playbackProgress.clamp(0.0, 1.0),
              minHeight: 6,
              borderRadius: BorderRadius.circular(4),
              backgroundColor: StudioColors.surfaceElevated,
              valueColor: AlwaysStoppedAnimation<Color>(
                controller.playbackReverse ? StudioColors.cyan : StudioColors.amber,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _formatPlaybackTime(elapsed, total),
                  style: const TextStyle(
                    fontSize: 12,
                    color: StudioColors.textSecondary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  controller.isBleConnected
                      ? 'Live Gimbal Armed'
                      : 'Offline Preview (Connect gimbal to move hardware)',
                  style: TextStyle(
                    fontSize: 11,
                    color: controller.isBleConnected
                        ? StudioColors.green
                        : StudioColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: program.isPlayable
                      ? () {
                          if (paused) {
                            controller.resumeMotionPlayback();
                          } else {
                            controller.startMotionPlayback(reverse: false);
                          }
                        }
                      : null,
                  icon: const Icon(Icons.play_arrow, size: 18),
                  label: Text(paused ? 'Resume' : 'Play'),
                ),
                FilledButton.tonalIcon(
                  onPressed: program.isPlayable
                      ? () => controller.startMotionPlayback(reverse: true)
                      : null,
                  icon: const Icon(Icons.replay, size: 18),
                  label: const Text('Reverse'),
                ),
                if (playing)
                  OutlinedButton.icon(
                    onPressed: controller.pauseMotionPlayback,
                    icon: const Icon(Icons.pause, size: 18),
                    label: const Text('Pause'),
                  ),
                if (playing || paused)
                  FilledButton.tonalIcon(
                    onPressed: () => controller.stopMotionPlayback(),
                    icon: const Icon(Icons.stop, size: 18),
                    label: const Text('Stop'),
                    style: FilledButton.styleFrom(
                      backgroundColor: StudioColors.red.withValues(alpha: 0.2),
                      foregroundColor: StudioColors.red,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'Repeat Mode',
              style: TextStyle(fontSize: 12, color: StudioColors.textSecondary),
            ),
            const SizedBox(height: 6),
            SegmentedButton<PlaybackRepeatMode>(
              segments: PlaybackRepeatMode.values
                  .map(
                    (mode) => ButtonSegment<PlaybackRepeatMode>(
                      value: mode,
                      label: Text(mode.label),
                    ),
                  )
                  .toList(),
              selected: <PlaybackRepeatMode>{program.repeatMode},
              onSelectionChanged: (set) => controller.updateProgramSettings(
                program.id,
                repeatMode: set.first,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Playback Speed', style: TextStyle(fontSize: 13)),
                Text(
                  '${program.playbackSpeed.toStringAsFixed(2)}x',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: StudioColors.amber,
                  ),
                ),
              ],
            ),
            Slider(
              value: program.playbackSpeed,
              min: 0.25,
              max: 2.0,
              divisions: 7,
              onChanged: (v) => controller.updateProgramSettings(
                program.id,
                playbackSpeed: v,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Gimbal Drive Command Mode',
              style: TextStyle(fontSize: 12, color: StudioColors.textSecondary),
            ),
            const SizedBox(height: 6),
            SegmentedButton<MotionDriveMode>(
              segments: MotionDriveMode.values
                  .map(
                    (mode) => ButtonSegment<MotionDriveMode>(
                      value: mode,
                      label: Text(mode.label),
                    ),
                  )
                  .toList(),
              selected: <MotionDriveMode>{program.driveMode},
              onSelectionChanged: (set) => controller.updateProgramSettings(
                program.id,
                driveMode: set.first,
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Return to Start Pose before playing',
                style: TextStyle(fontSize: 13),
              ),
              value: program.returnToStartFirst,
              onChanged: (v) => controller.updateProgramSettings(
                program.id,
                returnToStartFirst: v,
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Joy-Con Stick Override Stops Playback',
                style: TextStyle(fontSize: 13),
              ),
              subtitle: const Text(
                'Moving the Joy-Con thumbstick >35% cancels playback for safety.',
                style: TextStyle(fontSize: 11),
              ),
              value: controller.joyConOverrideStopsPlayback,
              onChanged: controller.setJoyConOverrideStopsPlayback,
            ),
          ],
        ),
      ),
    );
  }

  String _formatPlaybackTime(Duration elapsed, Duration total) {
    return '${widget.formatDuration(elapsed)} / ${widget.formatDuration(total)}';
  }
}

class _KeyframeSequenceCard extends StatelessWidget {
  const _KeyframeSequenceCard({
    required this.controller,
    required this.program,
  });

  final AppController controller;
  final MotionProgram program;

  Future<void> _editKeyframeAnglesDialog(
    BuildContext context,
    MotionKeyframe kf,
  ) async {
    final panCtrl = TextEditingController(
      text: kf.pose.panDeg.toStringAsFixed(1),
    );
    final tiltCtrl = TextEditingController(
      text: kf.pose.tiltDeg.toStringAsFixed(1),
    );
    final rollCtrl = TextEditingController(
      text: kf.pose.rollDeg.toStringAsFixed(1),
    );
    final labelCtrl = TextEditingController(text: kf.label);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit ${kf.label}'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Label',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: panCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Pan (°)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: tiltCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Tilt (°)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: rollCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Roll (°)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Apply'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final pan = double.tryParse(panCtrl.text) ?? kf.pose.panDeg;
      final tilt = double.tryParse(tiltCtrl.text) ?? kf.pose.tiltDeg;
      final roll = double.tryParse(rollCtrl.text) ?? kf.pose.rollDeg;
      controller.updateKeyframe(
        program.id,
        kf.id,
        kf.copyWith(
          label: labelCtrl.text.trim().isEmpty ? kf.label : labelCtrl.text.trim(),
          pose: GimbalPose(
            panDeg: pan.clamp(-180.0, 180.0),
            tiltDeg: tilt.clamp(-90.0, 90.0),
            rollDeg: roll.clamp(-45.0, 45.0),
          ),
        ),
      );
    }

    panCtrl.dispose();
    tiltCtrl.dispose();
    rollCtrl.dispose();
    labelCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kfs = program.keyframes;
    final pose = controller.currentPose;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.flag_outlined, color: StudioColors.cyan, size: 19),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'KEYFRAME SEQUENCE',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                Text(
                  '${kfs.length} pts',
                  style: const TextStyle(
                    fontSize: 12,
                    color: StudioColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () => controller.captureKeyframeToSelected(),
              icon: const Icon(Icons.add_circle_outline, size: 18),
              label: Text(
                'Capture Current Pose (${pose.panDeg.toStringAsFixed(1)}°, ${pose.tiltDeg.toStringAsFixed(1)}°, ${pose.rollDeg.toStringAsFixed(1)}°)',
              ),
            ),
            const SizedBox(height: 12),
            if (kfs.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Aim the gimbal using your Joy-Con or touch reticle, then tap Capture Current Pose to add Point A, Point B, and more.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: StudioColors.textSecondary,
                  ),
                ),
              )
            else
              ...List.generate(kfs.length, (index) {
                final kf = kfs[index];
                final badgeChar = String.fromCharCode(65 + (index % 26));
                final isActiveSegment =
                    controller.isMotionPlaying &&
                    controller.activeSegmentIndex == index;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: StudioColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isActiveSegment
                            ? StudioColors.amber
                            : StudioColors.border,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isActiveSegment
                                    ? StudioColors.amber
                                    : StudioColors.amber.withValues(alpha: 0.18),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                badgeChar,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: isActiveSegment
                                      ? Colors.black
                                      : StudioColors.amber,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    kf.label,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    'Pan ${kf.pose.panDeg.toStringAsFixed(1)}° · Tilt ${kf.pose.tiltDeg.toStringAsFixed(1)}° · Roll ${kf.pose.rollDeg.toStringAsFixed(1)}°',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: StudioColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Move Up',
                              onPressed: index > 0
                                  ? () => controller.reorderKeyframes(
                                      program.id,
                                      index,
                                      index - 1,
                                    )
                                  : null,
                              icon: const Icon(Icons.arrow_upward, size: 17),
                            ),
                            IconButton(
                              tooltip: 'Move Down',
                              onPressed: index < kfs.length - 1
                                  ? () => controller.reorderKeyframes(
                                      program.id,
                                      index,
                                      index + 2,
                                    )
                                  : null,
                              icon: const Icon(Icons.arrow_downward, size: 17),
                            ),
                            IconButton(
                              tooltip: 'Delete Keyframe',
                              onPressed: () =>
                                  controller.removeKeyframe(program.id, kf.id),
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: StudioColors.red,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () =>
                                  controller.goToKeyframePose(kf.pose),
                              icon: const Icon(Icons.near_me_outlined, size: 15),
                              label: const Text('Go To'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () async {
                                final fresh = await controller.captureFreshPose();
                                controller.updateKeyframe(
                                  program.id,
                                  kf.id,
                                  kf.copyWith(pose: fresh),
                                );
                              },
                              icon: const Icon(Icons.my_location, size: 15),
                              label: const Text('Overwrite Pose'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _editKeyframeAnglesDialog(context, kf),
                              icon: const Icon(Icons.tune, size: 15),
                              label: const Text('Edit Angles'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              index == 0
                                  ? 'Loop Return Duration'
                                  : 'Transition Duration',
                              style: const TextStyle(fontSize: 12),
                            ),
                            Text(
                              '${kf.transitionSec.toStringAsFixed(1)}s',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: StudioColors.amber,
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: kf.transitionSec,
                          min: 0.5,
                          max: 30.0,
                          divisions: 59,
                          onChanged: (v) => controller.updateKeyframe(
                            program.id,
                            kf.id,
                            kf.copyWith(transitionSec: v),
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Hold / Dwell Time',
                              style: TextStyle(fontSize: 12),
                            ),
                            Text(
                              '${kf.holdSec.toStringAsFixed(1)}s',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: StudioColors.cyan,
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: kf.holdSec,
                          min: 0.0,
                          max: 15.0,
                          divisions: 30,
                          onChanged: (v) => controller.updateKeyframe(
                            program.id,
                            kf.id,
                            kf.copyWith(holdSec: v),
                          ),
                        ),
                        Row(
                          children: [
                            const Text(
                              'Speed Curve',
                              style: TextStyle(fontSize: 12),
                            ),
                            const SizedBox(width: 10),
                            SpeedCurveBadge(curve: kf.speedCurve),
                            const Spacer(),
                            OutlinedButton.icon(
                              onPressed: () async {
                                final updated = await showBezierCurveEditorDialog(
                                  context: context,
                                  title: 'Speed Curve · ${kf.label}',
                                  initialCurve: kf.speedCurve,
                                  allowOvershoot: true,
                                  showSpeedOverlay: true,
                                );
                                if (updated != null) {
                                  controller.updateKeyframe(
                                    program.id,
                                    kf.id,
                                    kf.copyWith(speedCurve: updated),
                                  );
                                }
                              },
                              icon: const Icon(Icons.show_chart, size: 15),
                              label: const Text('Edit Bézier'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: SpeedCurvePreset.values
                              .where((p) => p != SpeedCurvePreset.custom)
                              .map((preset) {
                            final presetCurve = SpeedCurve.fromPreset(preset);
                            final selected = kf.speedCurve == presetCurve;
                            return ChoiceChip(
                              selected: selected,
                              showCheckmark: false,
                              label: Text(
                                preset.label,
                                style: const TextStyle(fontSize: 11),
                              ),
                              selectedColor:
                                  StudioColors.amber.withValues(alpha: 0.18),
                              backgroundColor: StudioColors.background,
                              onSelected: (_) => controller.updateKeyframe(
                                program.id,
                                kf.id,
                                kf.copyWith(speedCurve: presetCurve),
                              ),
                            );
                          }).toList(),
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

class _RecordedPathInspectorCard extends StatelessWidget {
  const _RecordedPathInspectorCard({
    required this.controller,
    required this.program,
    required this.formatDuration,
  });

  final AppController controller;
  final MotionProgram program;
  final String Function(Duration) formatDuration;

  @override
  Widget build(BuildContext context) {
    final start = program.startPose;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.gesture, color: StudioColors.cyan, size: 19),
                SizedBox(width: 8),
                Text(
                  'RECORDED PATH DETAILS',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Duration: ${formatDuration(program.baseDuration)} · Samples: ${program.samples.length}',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              'Start Pose: Pan ${start.panDeg.toStringAsFixed(1)}° · Tilt ${start.tiltDeg.toStringAsFixed(1)}° · Roll ${start.rollDeg.toStringAsFixed(1)}°',
              style: const TextStyle(
                fontSize: 12,
                color: StudioColors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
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
                      const Expanded(
                        child: Text(
                          'Path Speed Ramp (Time-Remap Bézier)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      SpeedCurveBadge(curve: program.pathSpeedCurve),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <SpeedCurvePreset>[
                      SpeedCurvePreset.linear,
                      SpeedCurvePreset.easeInOut,
                      SpeedCurvePreset.cinemaS,
                      SpeedCurvePreset.expoRamp,
                      SpeedCurvePreset.easeOut,
                    ].map((preset) {
                      final presetCurve = SpeedCurve.fromPreset(preset);
                      final selected = program.pathSpeedCurve == presetCurve;
                      return ChoiceChip(
                        selected: selected,
                        showCheckmark: false,
                        label: Text(
                          preset.label,
                          style: const TextStyle(fontSize: 11),
                        ),
                        selectedColor:
                            StudioColors.amber.withValues(alpha: 0.18),
                        backgroundColor: StudioColors.background,
                        onSelected: (_) => controller.updateProgramSettings(
                          program.id,
                          pathSpeedCurve: presetCurve,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final updated = await showBezierCurveEditorDialog(
                          context: context,
                          title: 'Path Speed Ramp · ${program.name}',
                          initialCurve: program.pathSpeedCurve,
                          allowOvershoot: false,
                          showSpeedOverlay: true,
                        );
                        if (updated != null) {
                          controller.updateProgramSettings(
                            program.id,
                            pathSpeedCurve: updated,
                          );
                        }
                      },
                      icon: const Icon(Icons.show_chart, size: 16),
                      label: const Text('Edit Bézier'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.tonalIcon(
                  onPressed: controller.isRecordingPath
                      ? controller.stopPathRecording
                      : controller.startPathRecording,
                  icon: const Icon(Icons.fiber_manual_record, size: 17),
                  label: Text(
                    controller.isRecordingPath
                        ? 'Stop Recording'
                        : 'Record New Take',
                  ),
                ),
                FilledButton.icon(
                  onPressed: program.samples.length >= 2
                      ? () {
                          final converted = controller
                              .convertSelectedRecordingToKeyframes();
                          if (converted != null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Converted into "${converted.name}" (${converted.keyframes.length} keyframes).',
                                ),
                              ),
                            );
                          }
                        }
                      : null,
                  icon: const Icon(Icons.auto_fix_high, size: 17),
                  label: const Text('Convert to Keyframes'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
