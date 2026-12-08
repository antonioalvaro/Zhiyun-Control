import 'package:flutter/material.dart';
import 'package:gamepads/gamepads.dart';
import 'package:weebill_joycon/controller/joycon_models.dart';
import 'package:weebill_joycon/theme/studio_theme.dart';

/// Visual vertical single Joy-Con diagram showing live stick deflection & mapped buttons.
class JoyConDiagram extends StatelessWidget {
  const JoyConDiagram({
    super.key,
    required this.config,
    required this.stickX,
    required this.stickY,
    required this.pressedButtons,
    required this.pressedRawKeys,
    required this.isRollModifierActive,
  });

  final JoyConConfig config;
  final double stickX;
  final double stickY;
  final Set<GamepadButton> pressedButtons;
  final Set<String> pressedRawKeys;
  final bool isRollModifierActive;

  bool _isTriggerPressed(InputTrigger? trigger) {
    if (trigger == null) return false;
    if (trigger.button != null && pressedButtons.contains(trigger.button)) {
      return true;
    }
    if (trigger.rawKey != null && pressedRawKeys.contains(trigger.rawKey)) {
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final isLeft = config.side == JoyConSide.left;
    final shellColor = isLeft
        ? const Color(0xFF0A4D68)
        : const Color(0xFF6B1E22);
    final shellBorder = isLeft
        ? const Color(0xFF1995C2)
        : const Color(0xFFE0484D);

    final shoulderModButton =
        isLeft ? GamepadButton.leftBumper : GamepadButton.rightBumper;
    final shoulderPrecisionButton =
        isLeft ? GamepadButton.leftTrigger : GamepadButton.rightTrigger;
    final topFace = isLeft ? GamepadButton.dpadUp : GamepadButton.y;
    final leftFace = isLeft ? GamepadButton.dpadLeft : GamepadButton.x;
    final rightFace = isLeft ? GamepadButton.dpadRight : GamepadButton.b;
    final bottomFace = isLeft ? GamepadButton.dpadDown : GamepadButton.a;
    final stickClick =
        isLeft ? GamepadButton.leftStick : GamepadButton.rightStick;
    final systemBtn = isLeft ? GamepadButton.back : GamepadButton.start;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.sports_esports,
                  color: shellBorder,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  isLeft ? 'SINGLE JOY-CON (L)' : 'SINGLE JOY-CON (R)',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    color: StudioColors.textSecondary,
                  ),
                ),
                const Spacer(),
                Text(
                  config.stickRotation.label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: StudioColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Vertical Joy-Con silhouette
                Container(
                  width: 116,
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 12,
                  ),
                  decoration: BoxDecoration(
                    color: shellColor.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(isLeft ? 38 : 16),
                      topRight: Radius.circular(isLeft ? 16 : 38),
                      bottomLeft: Radius.circular(isLeft ? 38 : 16),
                      bottomRight: Radius.circular(isLeft ? 16 : 38),
                    ),
                    border: Border.all(color: shellBorder, width: 1.6),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Shoulder chips
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _MiniButtonChip(
                            label: isLeft ? 'L' : 'R',
                            pressed: pressedButtons.contains(shoulderModButton),
                          ),
                          _MiniButtonChip(
                            label: isLeft ? 'ZL' : 'ZR',
                            pressed:
                                pressedButtons.contains(shoulderPrecisionButton),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // System (- / +)
                      Align(
                        alignment: isLeft
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: _MiniButtonChip(
                          label: isLeft ? '-' : '+',
                          pressed: pressedButtons.contains(systemBtn),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (isLeft) ...[
                        _StickVisual(
                          x: stickX,
                          y: stickY,
                          pressed: pressedButtons.contains(stickClick),
                          isRollMode: isRollModifierActive,
                        ),
                        const SizedBox(height: 14),
                        _FaceDiamond(
                          topLabel: '▲',
                          leftLabel: '◀',
                          rightLabel: '▶',
                          bottomLabel: '▼',
                          topPressed: pressedButtons.contains(topFace),
                          leftPressed: pressedButtons.contains(leftFace),
                          rightPressed: pressedButtons.contains(rightFace),
                          bottomPressed: pressedButtons.contains(bottomFace),
                        ),
                      ] else ...[
                        _FaceDiamond(
                          topLabel: 'X',
                          leftLabel: 'Y',
                          rightLabel: 'A',
                          bottomLabel: 'B',
                          topPressed: pressedButtons.contains(topFace),
                          leftPressed: pressedButtons.contains(leftFace),
                          rightPressed: pressedButtons.contains(rightFace),
                          bottomPressed: pressedButtons.contains(bottomFace),
                        ),
                        const SizedBox(height: 14),
                        _StickVisual(
                          x: stickX,
                          y: stickY,
                          pressed: pressedButtons.contains(stickClick),
                          isRollMode: isRollModifierActive,
                        ),
                      ],
                      const SizedBox(height: 10),
                      Align(
                        alignment: isLeft
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: _MiniButtonChip(
                          label: isLeft ? 'CAP' : 'HOME',
                          pressed: pressedButtons.contains(GamepadButton.home),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                // Live Mapping Legend
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _LegendRow(
                        input: 'Stick',
                        action: isRollModifierActive
                            ? 'Roll (X) + Tilt (Y)'
                            : 'Pan (X) + Tilt (Y)',
                        active: stickX.abs() > 0.05 || stickY.abs() > 0.05,
                      ),
                      const SizedBox(height: 6),
                      ...config.bindings.entries.take(7).map((entry) {
                        final isPressed = _isTriggerPressed(entry.value);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: _LegendRow(
                            input: entry.value.labelForSide(config.side),
                            action: entry.key.shortLabel,
                            active: isPressed,
                          ),
                        );
                      }),
                    ],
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

class _StickVisual extends StatelessWidget {
  const _StickVisual({
    required this.x,
    required this.y,
    required this.pressed,
    required this.isRollMode,
  });

  final double x;
  final double y;
  final bool pressed;
  final bool isRollMode;

  @override
  Widget build(BuildContext context) {
    final activeColor = isRollMode ? StudioColors.cyan : StudioColors.amber;
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF10151D),
        border: Border.all(
          color: pressed ? activeColor : StudioColors.borderStrong,
          width: pressed ? 2 : 1.2,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: Offset(x * 13, -y * 13),
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: (x.abs() > 0.05 || y.abs() > 0.05)
                    ? activeColor
                    : const Color(0xFF2D3644),
                border: Border.all(color: Colors.white24),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FaceDiamond extends StatelessWidget {
  const _FaceDiamond({
    required this.topLabel,
    required this.leftLabel,
    required this.rightLabel,
    required this.bottomLabel,
    required this.topPressed,
    required this.leftPressed,
    required this.rightPressed,
    required this.bottomPressed,
  });

  final String topLabel;
  final String leftLabel;
  final String rightLabel;
  final String bottomLabel;
  final bool topPressed;
  final bool leftPressed;
  final bool rightPressed;
  final bool bottomPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 66,
      height: 66,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 0,
            child: _FaceCircle(label: topLabel, pressed: topPressed),
          ),
          Positioned(
            left: 0,
            child: _FaceCircle(label: leftLabel, pressed: leftPressed),
          ),
          Positioned(
            right: 0,
            child: _FaceCircle(label: rightLabel, pressed: rightPressed),
          ),
          Positioned(
            bottom: 0,
            child: _FaceCircle(label: bottomLabel, pressed: bottomPressed),
          ),
        ],
      ),
    );
  }
}

class _FaceCircle extends StatelessWidget {
  const _FaceCircle({required this.label, required this.pressed});

  final String label;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: pressed ? StudioColors.amber : const Color(0xFF131922),
        border: Border.all(
          color: pressed ? StudioColors.amber : Colors.white24,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: pressed ? Colors.black : StudioColors.textPrimary,
        ),
      ),
    );
  }
}

class _MiniButtonChip extends StatelessWidget {
  const _MiniButtonChip({required this.label, required this.pressed});

  final String label;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: pressed ? StudioColors.amber : const Color(0xFF131922),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: pressed ? StudioColors.amber : Colors.white24,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: pressed ? Colors.black : StudioColors.textPrimary,
        ),
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.input,
    required this.action,
    required this.active,
  });

  final String input;
  final String action;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: active
            ? StudioColors.amber.withValues(alpha: 0.16)
            : StudioColors.surfaceElevated,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: active ? StudioColors.amber : StudioColors.border,
        ),
      ),
      child: Row(
        children: [
          Text(
            input,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: active ? StudioColors.amber : StudioColors.textPrimary,
            ),
          ),
          const Spacer(),
          Text(
            action,
            style: const TextStyle(
              fontSize: 11,
              color: StudioColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
