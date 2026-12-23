import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart' show Scene;
import 'package:shared_preferences/shared_preferences.dart';
import 'ui/game_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final prefs = await SharedPreferences.getInstance();
  Object? problem;
  try {
    await Scene.initializeStaticResources();
  } on Object catch (e) {
    problem = e;
  }
  runApp(MaterialApp(
    title: 'Marjan',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: teal, brightness: Brightness.dark)),
    // Large text is honoured up to a size the HUD can still hold.
    builder: (context, child) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.25, child: child!),
    home: problem == null
        ? GameScreen(prefs: prefs)
        : Scaffold(backgroundColor: ink, body: Center(child: Padding(padding: const EdgeInsets.all(32),
            child: Text('This device cannot run 3D graphics for Marjan.', style: type(18), textAlign: TextAlign.center)))),
  ));
}
