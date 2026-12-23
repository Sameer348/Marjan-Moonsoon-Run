import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marjan/sim/city.dart';
import 'package:marjan/sim/profile.dart';
import 'package:marjan/sim/world.dart';
import 'package:marjan/ui/menus.dart';
import 'package:marjan/ui/theme.dart';

void main() {
  Future<void> show(WidgetTester t, Widget w, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      builder: (c, child) => MediaQuery.withClampedTextScaling(minScaleFactor: 1.25, maxScaleFactor: 1.25, child: child!),
      home: Scaffold(body: w)));
    await t.pump(const Duration(milliseconds: 300));
  }

  // Overflow throws in tests, so building at each size is the check.
  for (final size in const [Size(568, 320), Size(932, 430), Size(1366, 1024)]) {
    testWidgets('every menu fits $size with large text', (t) async {
      final p = Profile()..story = 4..cash = 99999..pulse = true;
      final w = World(p, crowds: false)..startMission();
      void f() {}
      await show(t, TitleMenu(profile: p, onPlay: f, onSettings: f, onReset: f), size);
      await show(t, PauseMenu(world: w, onResume: f, onSettings: f, onQuit: f, onAbandon: f), size);
      await show(t, SettingsMenu(profile: p, onChanged: f, onClose: f), size);
      await show(t, ConfirmReset(onCancel: f, onConfirm: f), size);
      for (var i = 0; i < City.places.length; i++) {
        await show(t, ShopMenu(key: ValueKey(i), world: w, place: i, onClose: f), size);
      }
    });
  }

  testWidgets('buying an upgrade takes the cash once and stops when broke', (t) async {
    final p = Profile()..cash = 1600;
    final w = World(p, crowds: false);
    await show(t, ShopMenu(world: w, place: 0, onClose: () {}), const Size(932, 430));
    await t.tap(find.textContaining('Engine tuning'));
    await t.pump();
    expect((p.engine, p.cash), (1, 100));
    await t.tap(find.textContaining('Engine tuning'), warnIfMissed: false);
    await t.pump();
    expect((p.engine, p.cash), (1, 100));
  });

  testWidgets('a held pedal is released if its button disappears', (t) async {
    var down = false;
    await show(t, RoundButton(Icons.add, 'Gas', onDown: () => down = true, onUp: () => down = false), const Size(400, 300));
    final g = await t.startGesture(t.getCenter(find.byType(RoundButton)));
    expect(down, isTrue);
    await show(t, const SizedBox(), const Size(400, 300));
    expect(down, isFalse);
    await g.up();
  });
}
