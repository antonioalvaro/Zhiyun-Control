import 'dart:async';

import 'package:gamepads/gamepads.dart';
import 'package:weebill_joycon/controller/joycon_models.dart';

/// Metadata for an OS-paired gamepad or Joy-Con.
class ConnectedGamepadInfo {
  const ConnectedGamepadInfo({
    required this.id,
    required this.name,
    this.detectedSide,
  });

  final String id;
  final String name;
  final JoyConSide? detectedSide;

  bool get isJoyCon =>
      name.toLowerCase().contains('joy-con') ||
      name.toLowerCase().contains('joycon') ||
      detectedSide != null;
}

/// Wraps the `gamepads` plugin with lifecycle-safe controller listing and streams.
class GamepadService {
  Future<List<ConnectedGamepadInfo>> listConnected() async {
    final controllers = await Gamepads.list();
    final infos = <ConnectedGamepadInfo>[];
    for (final controller in controllers) {
      infos.add(
        ConnectedGamepadInfo(
          id: controller.id,
          name: controller.name,
          detectedSide: JoyConSide.detectFromName(controller.name),
        ),
      );
      await controller.dispose();
    }
    return infos;
  }

  Stream<GamepadConnectionEvent> get onConnected => Gamepads.onConnected;

  Stream<GamepadConnectionEvent> get onDisconnected => Gamepads.onDisconnected;

  Stream<NormalizedGamepadEvent> get normalizedEvents =>
      Gamepads.normalizedEvents;

  Stream<GamepadEvent> get rawEvents => Gamepads.events;
}
