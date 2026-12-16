import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'model.dart';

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
  mist('mist'),
  rain('rain'),
  storm('storm'),
  snow('snow'),
  petals('petals in the wind'),
  leaves('falling leaves');

  const Weather(this.label);
  final String label;
}

const _likely = {
  Season.winter: [
    Weather.snow,
    Weather.snow,
    Weather.snow,
    Weather.clear,
    Weather.clear,
    Weather.mist,
  ],
  Season.spring: [
    Weather.petals,
    Weather.petals,
    Weather.petals,
    Weather.clear,
    Weather.rain,
    Weather.storm,
  ],
  Season.summer: [
    Weather.rain,
    Weather.rain,
    Weather.storm,
    Weather.clear,
    Weather.clear,
  ],
  Season.autumn: [
    Weather.leaves,
    Weather.leaves,
    Weather.leaves,
    Weather.clear,
    Weather.mist,
    Weather.rain,
  ],
};

/// A dreamed weather, new every hour. It follows the season, not a forecast,
/// so it needs neither the internet nor a location.
Weather weatherAt(DateTime t) {
  final seed = stableHash('${t.year}-${t.month}-${t.day}-${t.hour}');
  final options = _likely[Season.of(t)]!;
  return options[Random(seed).nextInt(options.length)];
}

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
    weather = weatherAt(moment = this.clock());
    _look();
  }

  final DateTime Function() clock;
  final Random _random;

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

  /// How strongly [weather] shows; it fades out before another takes over.
  double amount = 1;

  /// Distance fallen by rain, snow and leaves. They follow real gravity.
  Offset fall = Offset.zero;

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

  bool get isWet => weather == Weather.rain || weather == Weather.storm;

  void slide(double hours) {
    _sliding = true;
    away = (away + hours).clamp(-24.0, 24.0);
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
    _look();

    final next = weatherAt(moment);
    if (next != weather) {
      amount -= dt * 0.9;
      if (amount <= 0) {
        amount = 0;
        weather = next;
      }
    } else {
      amount = min(1, amount + dt * 0.5);
    }

    final down = gravity.distance < 0.3
        ? const Offset(0, 1)
        : gravity / gravity.distance;
    fall += down * dt;

    flash *= exp(-dt * 5);
    if (weather == Weather.storm && amount > 0.6) {
      _nextFlash -= dt;
      if (_nextFlash < 0) {
        _nextFlash = 6 + _random.nextDouble() * 9;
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
    } else {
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
