import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart' show Scene;
import 'package:marjan/render/game_view.dart';
import 'package:marjan/sim/profile.dart';
import 'package:marjan/sim/world.dart';
import 'package:marjan/ui/game_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../test/bot.dart';

/// The test bot plays on a real screen, for visual checks and store shots.
/// flutter run -t tool/demo.dart --dart-define=JOB=4 --dart-define=HOUR=20
const job = int.fromEnvironment('JOB'), hour = int.fromEnvironment('HOUR', defaultValue: 16);
const rain = bool.fromEnvironment('RAIN');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft]);
  await Scene.initializeStaticResources();
  final p = Profile()
    ..story = job
    ..cash = 3450
    ..pulse = job > 2
    ..ammo = 90
    ..seenHelp = true;
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({'marjan.save': p.encode()});
  Bot? bot;
  var frames = 0, slow = 0.0, since = 0.0;
  runApp(MaterialApp(debugShowCheckedModeBanner: false, home: GameScreen(
    prefs: await SharedPreferences.getInstance(),
    pilot: (World w, Controls c, GameView v, double dt) {
      if (bot == null) {
        bot = Bot(w);
        w.clock = hour.toDouble();
      }
      if (rain) w.rain = .9;
      bot!.tick(dt);
      if (w.car == null) v.camYaw += (bot!.c.camYaw - v.camYaw) * .1;
      c
        ..moveX = bot!.c.moveX ..moveY = bot!.c.moveY ..throttle = bot!.c.throttle ..steer = bot!.c.steer
        ..attack = bot!.c.attack ..sprint = bot!.c.sprint ..handbrake = bot!.c.handbrake ..camYaw = bot!.c.camYaw;
      frames++;
      since += dt;
      if (dt > slow) slow = dt;
      if (since > 5) {
        debugPrint('demo fps ${(frames / since).round()} worst ${(slow * 1000).round()}ms at ${w.px.round()},${w.pz.round()} ${w.goalText} heat ${w.heatLevel}');
        frames = 0;
        since = slow = 0;
      }
    },
  )));
}
