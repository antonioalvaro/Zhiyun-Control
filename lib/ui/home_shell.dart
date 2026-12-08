import 'package:flutter/material.dart';
import 'package:weebill_joycon/state/app_controller.dart';
import 'package:weebill_joycon/theme/studio_theme.dart';
import 'package:weebill_joycon/ui/screens/connect_screen.dart';
import 'package:weebill_joycon/ui/screens/control_screen.dart';
import 'package:weebill_joycon/ui/screens/mapping_screen.dart';
import 'package:weebill_joycon/ui/screens/paths_screen.dart';

/// Top-level responsive navigation shell (Rail on desktop/tablet, Bar on mobile).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final pages = <Widget>[
          ControlScreen(
            controller: widget.controller,
            onOpenPathsTab: () => setState(() => _selectedIndex = 1),
            onOpenConnectTab: () => setState(() => _selectedIndex = 2),
          ),
          PathsScreen(controller: widget.controller),
          ConnectScreen(controller: widget.controller),
          MappingScreen(controller: widget.controller),
        ];

        return LayoutBuilder(
          builder: (context, constraints) {
            final useRail = constraints.maxWidth >= 760;

            return Scaffold(
              appBar: AppBar(
                title: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: StudioColors.amber.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.camera_enhance_outlined,
                        color: StudioColors.amber,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'Weebill-S Joy-Con',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                actions: [
                  if (widget.controller.isRecordingPath)
                    _AppBarMotionBadge(
                      label: 'REC',
                      color: StudioColors.red,
                      onTap: () => setState(() => _selectedIndex = 1),
                    )
                  else if (widget.controller.isMotionPlaying)
                    _AppBarMotionBadge(
                      label: 'PLAY ${(widget.controller.playbackProgress * 100).round()}%',
                      color: StudioColors.green,
                      onTap: () => setState(() => _selectedIndex = 1),
                    ),
                  if (widget.controller.isBleConnected ||
                      widget.controller.isMotionPlaying)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: TextButton.icon(
                        onPressed: widget.controller.emergencyStop,
                        icon: const Icon(
                          Icons.stop_circle_outlined,
                          color: StudioColors.red,
                          size: 18,
                        ),
                        label: const Text(
                          'STOP',
                          style: TextStyle(
                            color: StudioColors.red,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              body: useRail
                  ? Row(
                      children: [
                        NavigationRail(
                          selectedIndex: _selectedIndex,
                          onDestinationSelected: (i) =>
                              setState(() => _selectedIndex = i),
                          labelType: NavigationRailLabelType.all,
                          destinations: const [
                            NavigationRailDestination(
                              icon: Icon(Icons.control_camera_outlined),
                              selectedIcon: Icon(Icons.control_camera),
                              label: Text('Control'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.route_outlined),
                              selectedIcon: Icon(Icons.route),
                              label: Text('Paths'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.bluetooth_outlined),
                              selectedIcon: Icon(Icons.bluetooth_connected),
                              label: Text('Connect'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.tune_outlined),
                              selectedIcon: Icon(Icons.tune),
                              label: Text('Mapping'),
                            ),
                          ],
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(
                          child: IndexedStack(
                            index: _selectedIndex,
                            children: pages,
                          ),
                        ),
                      ],
                    )
                  : IndexedStack(
                      index: _selectedIndex,
                      children: pages,
                    ),
              bottomNavigationBar: useRail
                  ? null
                  : NavigationBar(
                      selectedIndex: _selectedIndex,
                      onDestinationSelected: (i) =>
                          setState(() => _selectedIndex = i),
                      destinations: const [
                        NavigationDestination(
                          icon: Icon(Icons.control_camera_outlined),
                          selectedIcon: Icon(Icons.control_camera),
                          label: 'Control',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.route_outlined),
                          selectedIcon: Icon(Icons.route),
                          label: 'Paths',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.bluetooth_outlined),
                          selectedIcon: Icon(Icons.bluetooth_connected),
                          label: 'Connect',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.tune_outlined),
                          selectedIcon: Icon(Icons.tune),
                          label: 'Mapping',
                        ),
                      ],
                    ),
            );
          },
        );
      },
    );
  }
}

class _AppBarMotionBadge extends StatelessWidget {
  const _AppBarMotionBadge({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.circle, size: 8, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
