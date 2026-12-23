import 'package:audioplayers/audioplayers.dart';
import 'sim/entities.dart';
import 'sim/profile.dart';
import 'sim/world.dart';

/// All sound. Every call is best effort: a device without audio still plays.
class Sound {
  Sound(this.profile);
  final Profile profile;
  final _pools = <String, AudioPool>{};
  final _loops = <String, AudioPlayer>{};
  final _volume = <String, double>{};
  AudioPlayer? _music;
  String? _track;
  int station = 0;
  double _since = 0;

  static const stations = [('radio_bazaar', 'Bazaar 91.4'), ('radio_monsoon', 'Monsoon FM'), (null, 'Radio off')];

  Future<void> init() async {
    try {
      await AudioPlayer.global.setAudioContext(AudioContextConfig(
        respectSilence: true, focus: AudioContextConfigFocus.mixWithOthers).build());
      _music = AudioPlayer()..setReleaseMode(ReleaseMode.loop);
      for (final c in Cue.values) {
        if (c == Cue.splash) continue;
        _pools[c.name] = await AudioPool.createFromAsset(path: 'audio/${c.name}.wav', maxPlayers: 3);
      }
      for (final l in const ['engine', 'rain', 'siren']) {
        final p = _loops[l] = AudioPlayer();
        await p.setReleaseMode(ReleaseMode.loop);
        await p.setSource(AssetSource('audio/$l.wav'));
      }
    } on Object {
      _pools.clear(); // no audio hardware
    }
  }

  void cue(Cue c) {
    if (!profile.sfx) return;
    _pools[c.name]?.start(volume: c == Cue.step ? .35 : .8).ignore();
  }

  void _loop(String name, double volume, [double? rate]) {
    final p = _loops[name];
    if (p == null) return;
    final v = profile.sfx ? volume : 0.0, was = _volume[name] ?? 0;
    if (v > .01 && was <= .01) p.resume().ignore();
    if (v <= .01 && was > .01) p.pause().ignore();
    if ((v - was).abs() > .02 || (v == 0 && was != 0)) p.setVolume(v).ignore();
    _volume[name] = v;
    if (rate != null && v > .01) p.setPlaybackRate(rate).ignore();
  }

  Future<void> _play(String? track) async {
    if (track == _track) return;
    _track = track;
    try {
      await _music?.stop();
      if (track != null && track == _track) {
        await _music?.play(AssetSource('audio/$track.m4a'), volume: track == 'title' ? .6 : .42);
      }
    } on Object {
      // Music is optional.
    }
  }

  void title() => _play(profile.music ? 'title' : null);

  /// Called every frame; talks to the platform about ten times a second.
  void frame(World w, double dt) {
    for (final c in w.cues.toSet()) {
      cue(c);
    }
    w.cues.clear();
    if ((_since += dt) < .1) return;
    _since = 0;
    final v = w.car;
    _loop('engine', v == null ? 0 : .22 + v.speed.abs() / v.spec.top * .25,
        v == null ? null : (v.type == CarType.truck ? .7 : v.type == CarType.bike || v.type == CarType.rickshaw ? 1.3 : .9) + v.speed.abs() / v.spec.top * .9);
    _loop('rain', w.rain * .5);
    _loop('siren', w.heat > 0 && w.wardensSee ? .22 : 0);
    _play(!profile.music ? null : w.heatLevel >= 2 && w.wardensSee ? 'chase'
        : v != null ? (w.heatLevel >= 2 && _track == 'chase' ? 'chase' : stations[station].$1) : null);
  }

  void hush() {
    for (final l in _loops.keys) {
      _loop(l, 0);
    }
  }

  void suspend() {
    hush();
    _play(null);
  }
}
