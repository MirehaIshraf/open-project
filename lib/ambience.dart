import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';

enum Season {
  winter('Winter'),
  spring('Spring'),
  summer('Summer'),
  autumn('Autumn');

  const Season(this.label);
  final String label;

  static Season of(DateTime t) => values[t.month % 12 ~/ 3];
}

enum Weather {
  clear('clear'),
  still('not a sound'),
  wind('heavy wind'),
  mist('mist'),
  rain('rain'),
  thunder('only thunder'),
  storm('storm'),
  cyclone('cyclone'),
  snow('snow'),
  petals('petals in the wind'),
  leaves('falling leaves');

  const Weather(this.label);
  final String label;
}

/// The weathers a season shuffles and deals. Snow is a rare guest.
const _deck = {
  Season.winter: [
    Weather.still,
    Weather.still,
    Weather.clear,
    Weather.mist,
    Weather.wind,
    Weather.rain,
    Weather.thunder,
    Weather.cyclone,
    Weather.snow,
  ],
  Season.spring: [
    Weather.still,
    Weather.petals,
    Weather.petals,
    Weather.clear,
    Weather.wind,
    Weather.rain,
    Weather.thunder,
    Weather.storm,
    Weather.cyclone,
  ],
  Season.summer: [
    Weather.still,
    Weather.clear,
    Weather.wind,
    Weather.rain,
    Weather.rain,
    Weather.thunder,
    Weather.storm,
    Weather.cyclone,
  ],
  Season.autumn: [
    Weather.still,
    Weather.still,
    Weather.leaves,
    Weather.leaves,
    Weather.clear,
    Weather.mist,
    Weather.wind,
    Weather.rain,
    Weather.thunder,
    Weather.cyclone,
  ],
};

enum _When { day, night, any }

/// Small impossible things that cross the horizon. Most grew out of images in
/// the stories at wretchedshadow.wordpress.com; [story] names which one.
enum Wonder {
  cyclist(_When.any, 20, 'Late for nothing, and pedalling anyway.'),
  schoolKid(_When.day, 24, 'The bird already knows the answers.'),
  deer(
    _When.night,
    28,
    'The deer are lost. The cuckoos gave the directions.',
    story: 'জন্মচক্র কিংবা পূণর্জন্ম',
  ),
  ship(
    _When.night,
    22,
    'A ship that exists only while the fireflies are lit.',
    story: 'জন্মচক্র কিংবা পূণর্জন্ম',
  ),
  starMaker(
    _When.night,
    24,
    'Someone has to make the holes the light comes through.',
    story: 'জন্মচক্র কিংবা পূণর্জন্ম',
  ),
  policeman(
    _When.any,
    24,
    'No cars tonight. Only people, passing like waves.',
    story: 'জন্মচক্র কিংবা পূণর্জন্ম',
  ),
  rickshaw(
    _When.any,
    22,
    'Two painted pigeons got tired of being painted.',
    story: 'জন্মচক্র কিংবা পূণর্জন্ম',
  ),
  boatman(
    _When.any,
    28,
    'After the rain, the yard became a river.',
    story: 'জন্মচক্র কিংবা পূণর্জন্ম',
  ),
  scarecrow(
    _When.night,
    24,
    'The fireflies asked for a room. He had an empty chest.',
    story: 'ঢিলেঢালা চামড়ার দুঃখ',
  ),
  cottage(
    _When.day,
    24,
    'You found the Where in Somewhere.',
    story: 'The Where in SomeWhere',
  ),
  cityWalker(
    _When.any,
    28,
    'She went home, and took the city with her.',
    story: 'শালিকের দিনগুলো',
  ),
  birdHeart(
    _When.day,
    22,
    'So that was the noise in your chest.',
    story: 'বিভ্রম',
  ),
  fish(
    _When.any,
    26,
    'A family of fish, out to see the world.',
    story: 'অপরিণত বিকেল',
  ),
  kite(
    _When.any,
    24,
    'She never said where she would fly it.',
    story: 'রোদের প্রহার',
  ),
  tram(
    _When.night,
    24,
    'The city has no tram. It is right on time.',
    story: 'অপেক্ষা',
  );

  const Wonder(this._when, this.seconds, this.caption, {this.story});
  final _When _when;
  final double seconds;
  final String caption;
  final String? story;

  bool fits(double night) => switch (_when) {
    _When.any => true,
    _When.day => night < 0.5,
    _When.night => night >= 0.5,
  };
}

/// The world around the bucket: hour, season, weather and passing wonders.
class Ambience {
  Ambience({DateTime Function()? clock, Random? random})
    : clock = clock ?? DateTime.now,
      _random = random ?? Random() {
    weather = Weather.clear;
    _look();
    _begin(_deal(first: true));
  }

  final DateTime Function() clock;
  final Random _random;

  /// How much this phone can draw smoothly: 2 is everything, 1 leaves out
  /// the finest touches, 0 also paints the background less often.
  int detail = 2;

  /// Hours the sky has been slid away from now.
  double away = 0;
  bool _sliding = false;
  double _rest = 0;

  late DateTime moment;
  late Season season;

  /// The hour of the day, stretched so the sun rises at 6 and sets at 18.
  late double hour;

  /// 0 in full daylight, 1 in full darkness.
  late double night;

  late Weather weather;

  /// Waiting for the present weather to fade, or for a wonder to finish.
  Weather? _coming;
  List<Weather> _dealt = [];
  Season? _dealtFor;
  double _spell = 0;
  double _slid = 0;

  /// Strength and direction of the wind, -1 to 1, with gusts.
  double wind = 0.1;
  double _windSide = 1;
  double _time = 0;

  /// How far the wind has carried the clouds and everything loose.
  double drift = 0;

  /// How strongly [weather] shows; it fades out before another takes over.
  double amount = 1;

  /// Distance fallen by rain, snow and leaves. They follow real gravity.
  Offset fall = Offset.zero;
  double _sinceLook = 0;

  double flash = 0;
  int boltSeed = 0;
  double _nextFlash = 4;

  Wonder? wonder;
  double wonderAge = 0;
  bool fromLeft = true;
  double _nextWonder = 5;
  final List<Wonder> _seen = [];

  /// A few words about the sky, such as "Winter night, snow".
  final note = ValueNotifier('');

  /// The wonder that was tapped, while its words are shown.
  final caption = ValueNotifier<Wonder?>(null);
  double _captionLeft = 0;

  /// 0 to 1 through the current wonder.
  double get wonderProgress =>
      wonder == null ? 0 : (wonderAge / wonder!.seconds).clamp(0, 1);

  /// 0 = new moon, 0.5 = full, as it really is today.
  double get moonPhase =>
      moment.toUtc().difference(DateTime.utc(2000, 1, 6, 18, 14)).inMinutes /
      (29.530588 * 24 * 60) %
      1;

  bool get isOvercast => switch (weather) {
    Weather.rain || Weather.thunder || Weather.storm || Weather.cyclone => true,
    _ => false,
  };

  /// 0 to 1: how far the cyclone has lifted the world off its feet.
  double get blow =>
      weather == Weather.cyclone ? amount * amount * (3 - 2 * amount) : 0;

  /// Nothing crosses the horizon in a silent night or a cyclone.
  static bool _empty(Weather? w) => w == Weather.still || w == Weather.cyclone;

  /// Deals other weather, for when the app is opened again.
  void refresh() => _spell = 0;

  Weather _deal({bool first = false}) {
    bool fits(Weather w) =>
        w != weather &&
        (w != Weather.still || night >= 0.5) &&
        !(first && w == Weather.cyclone);
    if (_dealtFor != season || !_dealt.any(fits)) {
      _dealtFor = season;
      _dealt = [..._deck[season]!]..shuffle(_random);
    }
    final next = _dealt.firstWhere(fits);
    _dealt.remove(next);
    return next;
  }

  void _begin(Weather next) {
    weather = next;
    _windSide = _random.nextBool() ? 1 : -1;
    _nextFlash = 1.5;
    _spell = switch (next) {
      Weather.cyclone => 34,
      Weather.snow => 50,
      _ => 55 + _random.nextDouble() * 45,
    };
  }

  /// Starts [next] at once, at full strength.
  void setWeather(Weather next) {
    _coming = null;
    _begin(next);
    amount = 1;
  }

  void slide(double hours) {
    _sliding = true;
    away = (away + hours).clamp(-24.0, 24.0);
    // Another hour has another weather.
    _slid += hours.abs();
    if (_slid > 4) {
      _slid = 0;
      _spell = 0;
    }
  }

  void letGo() {
    _sliding = false;
    _rest = 2.2;
  }

  void touchWonder() {
    caption.value = wonder;
    _captionLeft = 6;
  }

  void startWonder(Wonder w) {
    wonder = w;
    wonderAge = 0;
    fromLeft = _random.nextBool();
  }

  void tick(double dt, Offset gravity) {
    if (!_sliding && away != 0) {
      // Let go, and the sky drifts back to now.
      _rest -= dt;
      if (_rest < 0) away *= exp(-dt * 2.5);
      if (away.abs() < 0.01) away = 0;
    }
    // The clock is slow; a few looks a second are plenty.
    _sinceLook += dt;
    if (_sinceLook > 0.2 || _sliding || away != 0) {
      _sinceLook = 0;
      _look();
    }

    _time += dt;
    _spell -= dt;
    if (weather == Weather.still && night < 0.5) _spell = 0;
    if (_spell <= 0) _coming ??= _deal();
    if (_coming case final next? when wonder == null || !_empty(next)) {
      amount -= dt * (weather == Weather.cyclone ? 0.22 : 0.9);
      if (amount <= 0) {
        amount = 0;
        _coming = null;
        _begin(next);
      }
    } else {
      amount = min(1, amount + dt * (weather == Weather.cyclone ? 0.2 : 0.5));
    }

    final strength = switch (weather) {
      Weather.still => 0.0,
      Weather.wind => 0.75,
      Weather.storm => 0.55,
      Weather.thunder => 0.3,
      Weather.rain || Weather.leaves || Weather.petals => 0.25,
      Weather.cyclone => 1.0,
      _ => 0.1,
    };
    final gust = 0.8 + 0.2 * sin(_time * 0.9) + 0.12 * sin(_time * 2.3);
    final target = _windSide * strength * amount * gust;
    wind += (target - wind) * min(1, dt * 1.2);
    drift += wind * dt;

    final down = gravity.distance < 0.3
        ? const Offset(0, 1)
        : gravity / gravity.distance;
    fall += (down + Offset(wind * 0.8, 0)) * dt;

    flash *= exp(-dt * 5);
    final thunder = weather == Weather.thunder;
    if ((thunder || weather == Weather.storm || weather == Weather.cyclone) &&
        amount > 0.6) {
      _nextFlash -= dt;
      if (_nextFlash < 0) {
        _nextFlash =
            (thunder ? 3 : 6) + _random.nextDouble() * (thunder ? 5 : 9);
        flash = 1;
        boltSeed = _random.nextInt(1 << 20);
      }
    }

    if (wonder case final w?) {
      wonderAge += dt;
      if (wonderAge >= w.seconds) {
        wonder = null;
        _nextWonder = 7 + _random.nextDouble() * 12;
      }
    } else if (!_empty(weather) && !_empty(_coming)) {
      _nextWonder -= dt;
      if (_nextWonder < 0) startWonder(_choose());
    }

    if (caption.value != null) {
      _captionLeft -= dt;
      if (_captionLeft < 0) caption.value = null;
    }
  }

  /// Every fitting wonder gets its turn before one comes again.
  Wonder _choose() {
    List<Wonder> open() => [
      for (final w in Wonder.values)
        if (w.fits(night) && !_seen.contains(w)) w,
    ];
    var options = open();
    if (options.isEmpty) {
      _seen.removeWhere((w) => w.fits(night));
      options = open();
    }
    final pick = options[_random.nextInt(options.length)];
    _seen.add(pick);
    return pick;
  }

  void _look() {
    moment = clock().add(Duration(seconds: (away * 3600).round()));
    season = Season.of(moment);
    final h = moment.hour + moment.minute / 60 + moment.second / 3600;
    final (rise, set) = switch (season) {
      Season.winter => (6.6, 17.4),
      Season.summer => (5.3, 18.8),
      _ => (6.0, 18.0),
    };
    hour = h < rise
        ? h / rise * 6
        : h < set
        ? 6 + (h - rise) / (set - rise) * 12
        : 18 + (h - set) / (24 - set) * 6;
    double ease(double from, double to) {
      final t = ((hour - from) / (to - from)).clamp(0.0, 1.0);
      return t * t * (3 - 2 * t);
    }

    night = 1 - ease(5, 7) + ease(17.6, 19.6);
    final time = switch (hour) {
      < 5 => 'night',
      < 7 => 'dawn',
      < 11 => 'morning',
      < 15 => 'midday',
      < 17.4 => 'afternoon',
      < 19.2 => 'sunset',
      < 21 => 'evening',
      _ => 'night',
    };
    note.value = '${season.label} $time, ${weather.label}';
  }

  void dispose() {
    note.dispose();
    caption.dispose();
  }
}
