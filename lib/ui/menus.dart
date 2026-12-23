import 'package:flutter/material.dart';
import '../audio.dart';
import '../sim/city.dart';
import '../sim/missions.dart';
import '../sim/profile.dart';
import '../sim/world.dart';
import 'map.dart';
import 'theme.dart';

Widget _dim(Widget child) => ColoredBox(
  color: const Color(0x99081413),
  child: SafeArea(child: Center(child: Padding(padding: const EdgeInsets.all(10), child: Arrive(child: child)))));

Widget _head(String title, {String? sub, VoidCallback? onClose}) => Row(children: [
  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(title, style: type(22, w: FontWeight.w900)),
    if (sub != null) Text(sub, style: type(14, w: FontWeight.w500, c: const Color(0xFFCFC6B2))),
  ])),
  if (onClose != null) RoundButton(Icons.close, 'Close', size: 48, onTap: onClose),
]);

class TitleMenu extends StatelessWidget {
  const TitleMenu({super.key, required this.profile, required this.onPlay, required this.onSettings, required this.onReset});
  final Profile profile;
  final VoidCallback onPlay, onSettings, onReset;
  @override
  Widget build(BuildContext context) {
    final fresh = profile.story == 0 && profile.cash == 200;
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xE610201F), Color(0x9910201F), Color(0x0010201F)], stops: [0, .42, .75])),
      child: SafeArea(
        minimum: const EdgeInsets.symmetric(horizontal: 34, vertical: 14),
        child: Align(
          alignment: Alignment.centerLeft,
          child: SingleChildScrollView(
            child: SizedBox(width: 330, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('MARJAN', style: type(62, w: FontWeight.w900, c: gold, gap: 2).copyWith(height: 1)),
              const SizedBox(height: 6),
              const SizedBox(width: 292, height: 12, child: CustomPaint(painter: TruckTrim())),
              const SizedBox(height: 8),
              Text('Monsoon Run', style: type(24, w: FontWeight.w600)),
              const SizedBox(height: 24),
              WideButton(fresh ? 'Start' : 'Continue', onPlay, color: gold, icon: Icons.play_arrow_rounded,
                  trailing: fresh ? null : 'Job ${(profile.story + 1).clamp(1, story.length)} of ${story.length}'),
              const SizedBox(height: 10),
              WideButton('Settings', onSettings, icon: Icons.tune),
              if (!fresh) ...[const SizedBox(height: 10), WideButton('New game', onReset, color: const Color(0xFF2B4442), icon: Icons.refresh)],
              const SizedBox(height: 16),
              Text('Plays offline. No ads, no accounts, no data collected.', style: type(13, w: FontWeight.w500, c: const Color(0xFFDDD3BD))),
            ])),
          ),
        ),
      ),
    );
  }
}

class ConfirmReset extends StatelessWidget {
  const ConfirmReset({super.key, required this.onCancel, required this.onConfirm});
  final VoidCallback onCancel, onConfirm;
  @override
  Widget build(BuildContext context) => _dim(Panel(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
    _head('Erase your saved game?', sub: 'Cash, jobs, shops and lanterns will be lost. This cannot be undone.'),
    const SizedBox(height: 18),
    Row(children: [
      Expanded(child: WideButton('Keep it', onCancel)),
      const SizedBox(width: 10),
      Expanded(child: WideButton('Erase', onConfirm, color: red)),
    ]),
  ])));
}

class PauseMenu extends StatelessWidget {
  const PauseMenu({super.key, required this.world, required this.onResume, required this.onSettings, required this.onQuit, required this.onAbandon});
  final World world;
  final VoidCallback onResume, onSettings, onQuit, onAbandon;
  @override
  Widget build(BuildContext context) => _dim(Panel(width: 760, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Expanded(flex: 5, child: AspectRatio(aspectRatio: 1, child: CustomPaint(painter: MapPainter(world)))),
    const SizedBox(width: 20),
    Expanded(flex: 5, child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _head('Paused', sub: districtAt(world.px, world.pz).label),
      const SizedBox(height: 12),
      WideButton('Resume', onResume, color: gold, icon: Icons.play_arrow_rounded),
      const SizedBox(height: 8),
      if (world.mode != Phase.free) ...[
        WideButton('Give up this job', onAbandon, color: red, icon: Icons.flag),
        const SizedBox(height: 8),
      ],
      WideButton('Settings', onSettings, icon: Icons.tune),
      const SizedBox(height: 8),
      WideButton('Save and quit to title', onQuit, color: const Color(0xFF2B4442), icon: Icons.logout),
      const SizedBox(height: 14),
      Text('Jobs ${world.profile.story}/${story.length}    Lanterns ${world.profile.lanterns.length}/${City.lanterns.length}    Parcels ${world.profile.courierRuns}',
          style: type(14, w: FontWeight.w600)),
      const SizedBox(height: 10),
      Wrap(spacing: 12, runSpacing: 6, children: [
        for (final k in PlaceKind.values) Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(placeIcons[k], size: 16, color: placeColors[k]),
          const SizedBox(width: 4),
          Text(const ['Garage', 'Clinic', 'Wardens', 'Respray', 'Weapons', 'For sale'][k.index], style: type(13, w: FontWeight.w500)),
        ]),
      ]),
    ]))),
  ])));
}

class SettingsMenu extends StatefulWidget {
  const SettingsMenu({super.key, required this.profile, required this.onChanged, required this.onClose});
  final Profile profile;
  final VoidCallback onChanged, onClose;
  @override
  State<SettingsMenu> createState() => _SettingsMenuState();
}

class _SettingsMenuState extends State<SettingsMenu> {
  void _set(VoidCallback f) {
    setState(f);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    Widget toggle(String t, bool v, ValueChanged<bool> f) => MergeSemantics(child: Row(children: [
      Expanded(child: Text(t, style: type(16, w: FontWeight.w600))),
      Switch(value: v, onChanged: (x) => _set(() => f(x)), activeThumbColor: cream, activeTrackColor: teal),
    ]));
    return _dim(Panel(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      _head('Settings', onClose: widget.onClose),
      toggle('Music and radio', p.music, (v) => p.music = v),
      toggle('Sound effects', p.sfx, (v) => p.sfx = v),
      toggle('Vibration', p.haptics, (v) => p.haptics = v),
      const SizedBox(height: 8),
      Text('Graphics', style: type(16, w: FontWeight.w600)),
      const SizedBox(height: 8),
      Row(children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: Semantics(selected: p.quality == i,
              child: WideButton(const ['Fast', 'Balanced', 'Sharp'][i], () => _set(() => p.quality = i), color: p.quality == i ? gold : const Color(0xFF2B4442)))),
        ],
      ]),
      const SizedBox(height: 12),
      Text('Choose Fast if the game feels slow on your phone.', style: type(13, w: FontWeight.w500, c: const Color(0xFFCFC6B2))),
    ]))));
  }
}

class ShopMenu extends StatefulWidget {
  const ShopMenu({super.key, required this.world, required this.place, required this.onClose});
  final World world;
  final int place;
  final VoidCallback onClose;
  @override
  State<ShopMenu> createState() => _ShopMenuState();
}

class _ShopMenuState extends State<ShopMenu> {
  @override
  Widget build(BuildContext context) {
    final w = widget.world, p = w.profile, place = City.places[widget.place];
    Widget item(String t, int price, VoidCallback buy, {bool ok = true, String? note, IconData? icon}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: WideButton(t, () => setState(() {
        if (w.spend(price)) buy();
      }), icon: icon, trailing: note ?? '₹$price', enabled: ok && p.cash >= price));
    Widget upgrade(String t, IconData icon, int level, VoidCallback buy) => level >= 3
        ? item('$t  (3/3)', 0, () {}, ok: false, note: 'Done', icon: icon)
        : item('$t  ($level/3)', p.upgradePrice(level), buy, icon: icon);
    final rows = switch (place.kind) {
      PlaceKind.garage => [
        upgrade('Engine tuning', Icons.speed, p.engine, () => p.engine++),
        upgrade('Padded jacket', Icons.favorite, p.armour, () {
          p.armour++;
          w.health = w.maxHealth;
        }),
        upgrade('Running shoes', Icons.directions_run, p.stamina, () => p.stamina++),
      ],
      PlaceKind.clinic => [
        item('Full check-up', 100, () => w.health = w.maxHealth, ok: w.health < w.maxHealth, icon: Icons.favorite,
            note: w.health < w.maxHealth ? null : 'Healthy'),
      ],
      PlaceKind.post => [
        item('Pay your fines', 300 * w.heatLevel, w.clearHeat, ok: w.heat > 0 && !w.wardensSee, icon: Icons.shield,
            note: w.heat <= 0 ? 'Nothing owed' : w.wardensSee ? 'Lose them first' : null),
      ],
      PlaceKind.respray => [
        WideButton('Respray and repair', () => setState(w.respray), icon: Icons.format_paint,
            enabled: w.car != null && !w.wardensSee && p.cash >= 250,
            trailing: w.car == null ? 'Drive in first' : w.wardensSee ? 'You are being watched' : '₹250'),
      ],
      PlaceKind.armoury => [
        if (!p.pulse) Text('Meher will vouch for you after the job "Loose Change".', style: type(15, w: FontWeight.w500)),
        if (p.pulse) item('30 pulse charges', 150, () => p.ammo = (p.ammo + 30).clamp(0, 999), icon: Icons.bolt, note: p.ammo >= 999 ? 'Full' : null, ok: p.ammo < 999),
        if (p.pulse && !p.scatter) item('Scatter launcher', 3500, () {
          p.scatter = true;
          p.shells += 12;
        }, icon: Icons.blur_on),
        if (p.scatter) item('12 scatter shells', 200, () => p.shells = (p.shells + 12).clamp(0, 999), icon: Icons.blur_on, ok: p.shells < 999),
      ],
      PlaceKind.venture => [
        Text('Earns ₹${place.income} every minute you play.', style: type(15, w: FontWeight.w500)),
        const SizedBox(height: 10),
        p.ventures.contains(widget.place)
            ? item('Yours', 0, () {}, ok: false, note: 'Owned', icon: Icons.storefront)
            : item('Buy the business', place.price, () => p.ventures.add(widget.place), icon: Icons.storefront),
      ],
    };
    return _dim(Panel(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      _head(place.name, sub: 'You have ₹${p.cash}', onClose: widget.onClose),
      const SizedBox(height: 14),
      ...rows,
    ]))));
  }
}

/// Mission briefing, finale and first-run help share one card.
class StoryCard extends StatelessWidget {
  const StoryCard({super.key, required this.title, required this.body, required this.action, required this.onAction, this.onClose, this.reward});
  final String title, body, action;
  final int? reward;
  final VoidCallback onAction;
  final VoidCallback? onClose;
  @override
  Widget build(BuildContext context) => _dim(Panel(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
    _head(title, sub: reward == null ? null : 'Pays ₹$reward', onClose: onClose),
    const SizedBox(height: 10),
    Text(body, style: type(16, w: FontWeight.w500).copyWith(height: 1.45)),
    const SizedBox(height: 18),
    WideButton(action, onAction, color: gold, icon: Icons.play_arrow_rounded),
  ]))));
}

String stationName(Sound s) => Sound.stations[s.station].$2;
