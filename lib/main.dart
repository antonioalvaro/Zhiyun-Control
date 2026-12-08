import 'package:flutter/material.dart';
import 'package:weebill_joycon/state/app_controller.dart';
import 'package:weebill_joycon/theme/studio_theme.dart';
import 'package:weebill_joycon/ui/home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const WeebillJoyConApp());
}

class WeebillJoyConApp extends StatefulWidget {
  const WeebillJoyConApp({super.key});

  @override
  State<WeebillJoyConApp> createState() => _WeebillJoyConAppState();
}

class _WeebillJoyConAppState extends State<WeebillJoyConApp> {
  late final AppController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AppController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Weebill-S Joy-Con',
      debugShowCheckedModeBanner: false,
      theme: buildStudioTheme(),
      home: HomeShell(controller: _controller),
    );
  }
}
