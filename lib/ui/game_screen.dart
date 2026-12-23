import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart' show SceneView;
import 'package:shared_preferences/shared_preferences.dart';
import '../audio.dart';
import '../render/game_view.dart';
import '../sim/city.dart';
import '../sim/entities.dart';
import '../sim/profile.dart';
import '../sim/world.dart';
import 'map.dart';
import 'menus.dart';
import 'theme.dart';

enum _Sheet { none, title, reset, pause, settings, shop, brief, help, finale }

class _Pulse extends ChangeNotifier {
  void beat() => notifyListeners();
}

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.prefs, this.pilot});
  final SharedPreferences prefs;

  /// Lets tool/demo.dart play the game for device checks and screenshots.
  final void Function(World, Controls, GameView, double)? pilot;
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  static const _key = 'marjan.save';
  late Profile profile = Profile.decode(widget.prefs.getString(_key));
  late final Sound sound = Sound(profile);
  late World world = World(profile);
  late GameView view = GameView(world, profile.quality);
  final controls = Controls();
  final _frame = _Pulse(), _hud = _Pulse();
  late _Sheet sheet = widget.pilot == null ? _Sheet.title : _Sheet.none;
  _Sheet _back = _Sheet.title;
  int _shop = 0;
  Car? _wasIn;
  double _hudTime = 0, _saveTime = 0, _titleTime = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    sound.init().then((_) {
      if (mounted && sheet == _Sheet.title) sound.title();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    sound.suspend();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      if (sheet == _Sheet.title) sound.title();
      return;
    }
    _save();
    sound.suspend();
    if (sheet == _Sheet.none) _open(_Sheet.pause);
  }

  void _save() => widget.prefs.setString(_key, profile.encode()).ignore();

  void _open(_Sheet s) {
    setState(() => sheet = s);
    if (s != _Sheet.none) {
      _release();
      sound.hush();
    }
    if (s == _Sheet.title) sound.title();
  }

  void _release() => controls
    ..moveX = 0
    ..moveY = 0
    ..throttle = 0
    ..steer = 0
    ..attack = false
    ..sprint = false
    ..handbrake = false;

  void _tick(Duration _, double dt) {
    dt = min(dt, .05);
    if (sheet == _Sheet.title || (sheet == _Sheet.settings && _back == _Sheet.title) || sheet == _Sheet.reset) {
      view.frame(dt);
      view.cinematic(_titleTime += dt);
      return;
    }
    if (sheet == _Sheet.none) {
      controls.camYaw = view.camYaw;
      widget.pilot?.call(world, controls, view, dt);
      world.update(dt, controls);
      // Buttons and wrecks change this between ticks, so compare with last frame.
      if (world.car != _wasIn) {
        _wasIn = world.car;
        _release();
        setState(() {});
      }
      _react();
      sound.frame(world, dt);
      if (world.finished) {
        world.finished = false;
        _open(_Sheet.finale);
      }
      if ((_saveTime += dt) > 4 && world.dirty) {
        _saveTime = 0;
        world.dirty = false;
        _save();
      }
    }
    view.frame(dt);
    _frame.beat();
    if ((_hudTime += dt) > .08) {
      _hudTime = 0;
      _hud.beat();
    }
  }

  void _react() {
    for (final c in world.cues) {
      final hard = c == Cue.boom || c == Cue.crash;
      if (hard) view.shake(c == Cue.boom ? 1.2 : .7);
      if (!profile.haptics) continue;
      if (hard) HapticFeedback.heavyImpact();
      if (c == Cue.hit || c == Cue.scatter) HapticFeedback.mediumImpact();
      if (c == Cue.pickup) HapticFeedback.lightImpact();
    }
  }

  void _newGame() {
    final old = profile;
    setState(() {
      // Same object, so sound and world keep their reference.
      profile
        ..cash = 200 ..story = 0 ..ammo = 0 ..shells = 0 ..courierRuns = 0
        ..engine = 0 ..armour = 0 ..stamina = 0 ..pulse = false ..scatter = false
        ..lanterns = {} ..ventures = {} ..seenHelp = false;
      assert(identical(old, profile));
      world = World(profile);
      view = GameView(world, profile.quality);
    });
    _save();
    _play();
  }

  void _play() {
    view.snap();
    sound.suspend();
    _open(profile.seenHelp ? _Sheet.none : _Sheet.help);
  }

  void _onBack() {
    switch (sheet) {
      case _Sheet.none:
        _open(_Sheet.pause);
      case _Sheet.title:
        SystemNavigator.pop();
      case _Sheet.settings:
        _open(_back);
      case _Sheet.reset:
        _open(_Sheet.title);
      default:
        _open(_Sheet.none);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (did, _) {
      if (!did) _onBack();
    },
    child: Scaffold(
      backgroundColor: ink,
      resizeToAvoidBottomInset: false,
      body: Stack(fit: StackFit.expand, children: [
        SceneView(view.scene, key: ObjectKey(view), cameraBuilder: (_) => view.camera, onTick: _tick, warmUp: true,
            loadingBuilder: (_, _) => Center(child: Text('Opening the shutters…', style: type(18)))),
        if (sheet != _Sheet.title)
          IgnorePointer(child: CustomPaint(painter: _Rain(world, _frame))),
        if (sheet == _Sheet.none) ..._play3d(),
        switch (sheet) {
          _Sheet.none => const SizedBox.shrink(),
          _Sheet.title => TitleMenu(profile: profile, onPlay: _play, onReset: () => _open(_Sheet.reset), onSettings: () {
            _back = _Sheet.title;
            _open(_Sheet.settings);
          }),
          _Sheet.reset => ConfirmReset(onCancel: () => _open(_Sheet.title), onConfirm: _newGame),
          _Sheet.pause => PauseMenu(world: world, onResume: () => _open(_Sheet.none), onSettings: () {
            _back = _Sheet.pause;
            _open(_Sheet.settings);
          }, onAbandon: () {
            world.failMission('You walked away');
            _open(_Sheet.none);
          }, onQuit: () {
            if (world.mode != Phase.free) world.failMission('You walked away');
            _save();
            _open(_Sheet.title);
          }),
          _Sheet.settings => SettingsMenu(profile: profile, onClose: () => _open(_back), onChanged: () {
            view.setQuality(profile.quality);
            _save();
            if (_back == _Sheet.title) sound.title();
          }),
          _Sheet.shop => ShopMenu(world: world, place: _shop, onClose: () {
            _save();
            _open(_Sheet.none);
          }),
          _Sheet.brief => StoryCard(title: world.nextMission!.title, body: world.nextMission!.brief, reward: world.nextMission!.reward,
              action: 'Take the job', onClose: () => _open(_Sheet.none), onAction: () {
            world.startMission();
            _open(_Sheet.none);
          }),
          _Sheet.help => StoryCard(title: 'Welcome home, Zari', action: 'Step outside',
              body: 'Left thumb walks or steers. Drag the right side of the screen to look around.\n'
                  'Stand near any vehicle to drive it. Follow the gold line on the map to your next job.\n'
                  'Trouble raises your Heat. Break line of sight, or visit a respray shop, to lose the wardens.',
              onAction: () {
            profile.seenHelp = true;
            _save();
            _open(_Sheet.none);
          }),
          _Sheet.finale => StoryCard(title: 'Khan & Daughter', action: 'Keep driving',
              body: 'The debts are cancelled, the lock is gone and the kettle is on. '
                  'The city is still yours to explore: parcels to run, shops to buy, lost lanterns to find.\n\nThank you for playing.',
              onAction: () => _open(_Sheet.none)),
        },
      ]),
    ),
  );

  List<Widget> _play3d() {
    final car = world.car != null;
    return [
      Positioned.fill(child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: (d) => view.orbit(d.delta.dx * .0062, d.delta.dy * .0045))),
      ListenableBuilder(listenable: _frame, builder: (_, _) => IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(
        gradient: RadialGradient(radius: 1, colors: [const Color(0x00D9412B), red.withValues(alpha: world.hurt * .7)], stops: const [.6, 1]))))),
      SafeArea(minimum: const EdgeInsets.all(14), child: Stack(children: [
        Align(alignment: Alignment.bottomLeft, child: _Stick(key: ValueKey(car), wheel: car, onMove: (x, y) {
          if (car) {
            controls.steer = x;
          } else {
            controls
              ..moveX = x
              ..moveY = -y;
          }
        })),
        Align(alignment: Alignment.bottomRight, child: ListenableBuilder(listenable: _hud, builder: (_, _) => car ? _driveButtons() : _footButtons())),
        ListenableBuilder(listenable: _hud, builder: (_, _) => _status()),
        Align(alignment: Alignment.topLeft, child: Semantics(label: 'Map. Opens the pause menu', button: true, child: GestureDetector(
          onTap: () => _open(_Sheet.pause),
          child: SizedBox.square(dimension: 118, child: CustomPaint(painter: MapPainter(world, heading: () => view.camYaw, repaint: _frame)))))),
        Align(alignment: Alignment.topRight, child: RoundButton(Icons.pause, 'Pause', size: 48, onTap: () => _open(_Sheet.pause))),
      ])),
    ];
  }

  Widget _footButtons() {
    final near = world.nearestCar;
    return SizedBox(width: 216, height: 176, child: Stack(children: [
      Positioned(right: 0, bottom: 0, child: RoundButton(world.weapon == Weapon.baton ? Icons.sports_mma : world.weapon == Weapon.pulse ? Icons.bolt : Icons.blur_on,
          'Attack with ${world.weapon.label}', size: 82, color: red, badge: world.ammo < 0 ? null : '${world.ammo}',
          onDown: () => controls.attack = true, onUp: () => controls.attack = false)),
      Positioned(right: 94, bottom: 0, child: RoundButton(Icons.directions_run, 'Sprint', size: 60,
          onDown: () => controls.sprint = true, onUp: () => controls.sprint = false)),
      if (profile.pulse) Positioned(right: 82, bottom: 72, child: RoundButton(Icons.cached, 'Change weapon', size: 50, onTap: world.cycleWeapon)),
      if (near != null) Positioned(right: 4, bottom: 96, child: RoundButton(Icons.directions_car, 'Get in the ${near.spec.name}', size: 68, color: teal, onTap: world.enterCar)),
    ]));
  }

  Widget _driveButtons() => SizedBox(width: 262, height: 184, child: Stack(children: [
    Positioned(right: 0, bottom: 0, child: RoundButton(Icons.keyboard_double_arrow_up, 'Accelerate', size: 88, color: teal,
        onDown: () => controls.throttle = 1, onUp: () => controls.throttle = 0)),
    Positioned(right: 98, bottom: 0, child: RoundButton(Icons.keyboard_double_arrow_down, 'Brake and reverse', size: 70, color: red,
        onDown: () => controls.throttle = -1, onUp: () => controls.throttle = 0)),
    Positioned(right: 80, bottom: 80, child: RoundButton(Icons.swap_calls, 'Drift', size: 58,
        onDown: () => controls.handbrake = true, onUp: () => controls.handbrake = false)),
    Positioned(right: 178, bottom: 0, child: RoundButton(Icons.campaign, 'Horn', size: 50, onTap: world.honk)),
    if (world.weapon != Weapon.baton) Positioned(right: 146, bottom: 78, child: RoundButton(Icons.bolt, 'Shoot', size: 56, color: red, badge: '${world.ammo}',
        onDown: () => controls.attack = true, onUp: () => controls.attack = false)),
    Positioned(right: 6, bottom: 100, child: RoundButton(Icons.exit_to_app, 'Get out', size: 58, color: gold, onTap: world.leaveCar)),
  ]));

  Widget _status() {
    final w = world, v = w.car;
    final mins = (w.clock % 1 * 60).floor();
    Widget chip(IconData i, String t, VoidCallback f) => Press(label: t, onTap: f, child: Container(
      height: 48, padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(color: ink.withValues(alpha: .72), borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(i, color: gold, size: 20), const SizedBox(width: 8), Text(t, style: type(14))])));
    Widget bar(String label, double f, Color c) => Semantics(label: '$label ${(f * 100).round()} percent', child: Container(
      width: 128, height: 9, margin: const EdgeInsets.only(top: 4),
      decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(5)),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(widthFactor: f.clamp(0, 1), child: DecoratedBox(decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(5)), child: const SizedBox.expand()))));
    return Stack(children: [
      Positioned(left: 130, top: 2, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('₹${profile.cash}', style: type(21, w: FontWeight.w900, c: gold, shadow: true)),
        Text('${w.clock.floor().toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}  ${districtAt(w.px, w.pz).label}', style: type(13, shadow: true)),
        bar('Health', w.health / w.maxHealth, w.health < 35 ? red : leaf),
        if (v != null) bar('Vehicle', v.health / v.spec.health, cream),
        const SizedBox(height: 5),
        if (w.heat > 0) Semantics(label: 'Heat ${w.heatLevel} of 5', child: Row(children: [
          for (var i = 0; i < 5; i++) Icon(Icons.local_fire_department, size: 21,
              color: i < w.heatLevel ? (w.wardensSee || (w.time * 3).floor().isEven ? red : gold) : const Color(0x77000000),
              shadows: const [Shadow(blurRadius: 4)]),
        ])),
      ])),
      if (v != null) Align(alignment: const Alignment(0, 1), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('${(v.speed.abs() * 3.6).round()}', style: type(30, w: FontWeight.w900, shadow: true)),
        Text('km/h  ${v.spec.name}', style: type(12, shadow: true)),
      ])),
      Align(alignment: Alignment.topCenter, child: Padding(padding: const EdgeInsets.only(left: 190, right: 60), child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (w.goalText != null) Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: ink.withValues(alpha: .72), borderRadius: BorderRadius.circular(10)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: Text(w.goalText!, style: type(15))),
            if (w.timer != null) ...[const SizedBox(width: 10), Text('${w.timer!.ceil()}s', style: type(17, w: FontWeight.w900, c: w.timer! < 15 ? const Color(0xFFFF8A73) : gold))],
          ])),
        if (w.arrest > .2) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Break away!', style: type(18, c: const Color(0xFFFF8A73), shadow: true))),
        const SizedBox(height: 8),
        AnimatedSwitcher(duration: const Duration(milliseconds: 200), switchInCurve: easeOut, child: w.banner == null ? const SizedBox.shrink()
            : Column(key: ValueKey(w.banner), children: [
          Text(w.banner!, textAlign: TextAlign.center, style: type(24, w: FontWeight.w900, c: gold, shadow: true)),
          if (w.bannerSub != null) Text(w.bannerSub!, textAlign: TextAlign.center, style: type(15, shadow: true)),
        ])),
      ]))),
      if (w.line != null) Align(alignment: const Alignment(0, .62), child: Container(
        constraints: const BoxConstraints(maxWidth: 330), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: ink.withValues(alpha: .82), borderRadius: BorderRadius.circular(10)),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: '${w.line!.$1}  ', style: type(14, w: FontWeight.w900, c: gold)),
          TextSpan(text: w.line!.$2, style: type(14, w: FontWeight.w500)),
        ])))),
      if (w.line == null) Align(alignment: Alignment(0, v == null ? 1 : .5), child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (w.canStart) chip(Icons.assignment, 'Job: ${w.nextMission!.title}', () => _open(_Sheet.brief))
        else if (w.jobNeedsCalm) Text('Lose the wardens to start this job', style: type(15, shadow: true))
        else if (w.placeHere != null) chip(Icons.storefront, City.places[w.placeHere!].name, () {
          _shop = w.placeHere!;
          _open(_Sheet.shop);
        })
        else if (v != null && w.mode == Phase.free && w.heat <= 0 && v.speed.abs() < 6) ...[
          chip(Icons.inventory_2, 'Courier run', w.startCourier),
          const SizedBox(width: 8),
          chip(Icons.radio, stationName(sound), () => sound.station = (sound.station + 1) % Sound.stations.length),
        ],
      ])),
    ]);
  }
}

/// Floating thumb stick; [wheel] mode only reports sideways travel.
class _Stick extends StatefulWidget {
  const _Stick({super.key, required this.wheel, required this.onMove});
  final bool wheel;
  final void Function(double x, double y) onMove;
  @override
  State<_Stick> createState() => _StickState();
}

class _StickState extends State<_Stick> {
  int? _id;
  Offset _from = Offset.zero, _d = Offset.zero;
  static const _r = 56.0;

  void _move(Offset p) {
    var d = p - _from;
    if (widget.wheel) d = Offset(d.dx, 0);
    if (d.distance > _r) d = d / d.distance * _r;
    setState(() => _d = d);
    widget.onMove(d.dx / _r, d.dy / _r);
  }

  void _end(PointerEvent e) {
    if (!mounted || e.pointer != _id) return;
    _id = null;
    setState(() => _d = Offset.zero);
    widget.onMove(0, 0);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.wheel ? 'Steering pad' : 'Movement stick',
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_id != null) return;
        _id = e.pointer;
        _from = e.localPosition;
      },
      onPointerMove: (e) {
        if (mounted && e.pointer == _id) _move(e.localPosition);
      },
      onPointerUp: _end,
      onPointerCancel: _end,
      child: SizedBox(width: 210, height: 170, child: Align(alignment: Alignment.bottomLeft, child: SizedBox(
        width: widget.wheel ? 176 : 140, height: widget.wheel ? 84 : 140,
        child: DecoratedBox(
          decoration: BoxDecoration(color: ink.withValues(alpha: .38), borderRadius: BorderRadius.circular(70),
              border: Border.all(color: cream.withValues(alpha: .5), width: 2)),
          child: Stack(alignment: Alignment.center, children: [
            if (widget.wheel) const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Icon(Icons.chevron_left, color: cream, size: 30), Icon(Icons.chevron_right, color: cream, size: 30)])),
            Transform.translate(offset: _d, child: Container(width: 62, height: 62,
                decoration: BoxDecoration(shape: BoxShape.circle, color: gold.withValues(alpha: .85), border: Border.all(color: cream, width: 2)))),
          ]),
        ),
      ))),
    ),
  );
}

/// Rain streaks on the lens side of the scene; costs one draw call.
class _Rain extends CustomPainter {
  _Rain(this.w, Listenable tick) : super(repaint: tick);
  final World w;
  static final _seeds = List.generate(150, (i) {
    final r = Random(i);
    return (r.nextDouble(), r.nextDouble(), .7 + r.nextDouble() * .6);
  });
  @override
  void paint(Canvas canvas, Size size) {
    if (w.rain < .04) return;
    final slant = 10 + (w.car?.speed.abs() ?? 0) * .4;
    final path = Path();
    for (final (x, y, s) in _seeds.take((150 * w.rain).round())) {
      final py = (y + w.time * 1.7 * s) % 1.1 * size.height, px = (x * 1.1 - py / size.height * .06) * size.width;
      path
        ..moveTo(px, py)
        ..lineTo(px - slant * .3, py + 24 * s);
    }
    canvas.drawPath(path, Paint()..color = const Color(0x66DCEBEA)..style = PaintingStyle.stroke..strokeWidth = 1.2);
  }

  @override
  bool shouldRepaint(_Rain old) => old.w != w;
}
