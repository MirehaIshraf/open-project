import 'dart:math';

import 'ambience.dart';
import 'model.dart';

/// Everything the robot knows how to say. It looks at the plan in its hands,
/// the clock and the sky before it opens its mouth.
class RobotWords {
  RobotWords(this._random);
  final Random _random;
  final List<String> _said = [];

  /// Any of [lines] that was not heard lately.
  String pick(List<String> lines) {
    final fresh = [
      for (final l in lines)
        if (!_said.contains(l)) l,
    ];
    final from = fresh.isEmpty ? lines : fresh;
    final line = from[_random.nextInt(from.length)];
    _said
      ..remove(line)
      ..add(line);
    if (_said.length > 40) _said.removeAt(0);
    return line;
  }

  static String name(Orb o) {
    final title = o.title.replaceAll('\n', ' ').trim();
    final letters = title.runes.toList();
    return letters.length <= 24
        ? '“$title”'
        : '“${String.fromCharCodes(letters.take(22)).trim()}…”';
  }

  String curse() =>
      pick(const ['#@%&!', '%*#@!!', '@#&%*!', '&#%@?!', '*%@#&!', '#%&!!*']);

  String mutter() => pick(const [
    'Oh, RIVETS.',
    'Son of a toaster!',
    'What the flux…',
    'Rust and bolts!',
    'Holy sprocket.',
    'Grease and gravy!',
    'By my uncle the dishwasher!',
  ]);

  /// Said with the ball [o] in its hands, thrown [times] times so far.
  String about(Orb o, int times, Ambience sky, DateTime now) {
    final plan = name(o);
    final waiting = now.difference(o.createdAt).inDays;
    final asleep = now.difference(o.touchedAt).inDays;
    final hour = sky.moment.hour;
    // The most telling thing first.
    if (times >= 5) {
      return pick([
        '$plan, $times times! Just DO it, or delete it.',
        'Throw number $times for $plan. It comes back. They all do.',
      ]);
    }
    if (times >= 3) {
      return pick([
        '$plan again? Are you running from it?',
        'That is $times times for $plan. I am starting to see a pattern.',
        'You keep throwing $plan. What did it do to you?',
      ]);
    }
    final lines = <String>[
      if (o.isHeart) ...[
        'That one is your HEART! Both hands, please.',
        'You threw your own heart. Who raised you?',
      ],
      if (waiting > 20) '$waiting days it waited for you. And you throw it.',
      if (asleep > 6) '$plan was asleep. Now look at it.',
      if (o.reminder != null) 'It has an alarm. It would ring on the FLOOR.',
      for (final a in o.attachments.take(1))
        switch (a.kind) {
          AttachmentKind.image => 'There is a picture in this one, you know.',
          AttachmentKind.audio =>
            'There is a recording in there. It heard that.',
          AttachmentKind.pdf => 'I just filed this paperwork.',
        },
      if (o.quotes.isNotEmpty) 'Wise words inside. On the floor. Very wise.',
      if (hour < 5)
        'It is ${hour == 0 ? 'past midnight' : '$hour in the morning'}. Go to bed. Let ME go to bed.',
      ...switch (sky.weather) {
        Weather.rain || Weather.storm => const ['In the rain. Of course.'],
        Weather.cyclone => const ['There is a CYCLONE and you throw things?!'],
        Weather.snow => const ['My knees are freezing. My KNEES.'],
        Weather.thunder => const ['I am made of metal. There is lightning.'],
        _ => const <String>[],
      },
    ];
    // Something personal is better than something general.
    if (lines.isNotEmpty && _random.nextDouble() < 0.75) return pick(lines);
    return pick([
      '$plan does not live on the floor.',
      'Is this how we treat $plan?',
      'Do you think $plan walks home alone?',
      'Nice arm. Wrong direction.',
      'I have a diploma, you know.',
      'I was having such a good day.',
    ]);
  }

  String yes(int rescues) => rescues > 0 && rescues % 10 == 0
      ? 'Yesss! Rescue number $rescues. Where is my medal?'
      : pick(const [
          'Yesss!',
          'YES! Did you see that?',
          'Yesss. Still got it.',
          'Boom. Yesss!',
          'Nothing but bucket. Yesss!',
          'Yes! And stay there!',
        ]);

  String again() => pick(const [
    'Again?!',
    'You did NOT.',
    'Oh, it is a GAME to you.',
    'Right. I am getting the plane.',
  ]);

  String flying(double temper) => temper > 4
      ? pick(const [
          'OUT OF MY SKY!',
          'FASTER, YOU OLD BEDSHEET!',
          'I did not ask for this job!',
        ])
      : pick(const [
          'The Wright brothers would weep.',
          'Built in 1903. Like my patience.',
          'Please remain seated.',
          'Twelve seconds of fuel. Plenty.',
        ]);

  String many(int count) => pick([
    '$count of them. At ONCE.',
    'All $count of you. In a LINE.',
    'Fine. FINE. Bring the cannon.',
  ]);

  String spilled(int count) => pick([
    'You turned the whole world over.',
    if (count > 3) '$count on the floor. It was one bucket. ONE.',
    'Was that an earthquake or was that you?',
  ]);

  String foreseen() => pick(const [
    'Saw that coming.',
    'You always throw it there.',
    'I read you like a manual.',
    'Predictable.',
  ]);

  String physics() => pick(const [
    'Physics. Look it up.',
    'Boing. Like I planned.',
    'I did the maths.',
  ]);

  String net() => pick(const [
    'ENOUGH.',
    'That is IT. Nobody leaves.',
    'You made me do this.',
  ]);

  String peace() => pick(const [
    'Ahhh… Finally. Peace.',
    'Listen. Nothing is falling.',
    'Ohhh, my back.',
  ]);

  String tug() => pick(const [
    'Nice try.',
    'It is a net. That is the point.',
    'I tied it myself.',
    'Pull harder. I am on holiday.',
  ]);

  String newcomer(Orb o) => pick([
    'You made a NEW one? Now?',
    '${name(o)}. Of course. Right now.',
    'No. No no no. I just sat down.',
  ]);

  String opening(int heave) => const [
    'Hhnnng…',
    'Every… single… time…',
    'My poor… hinges…',
    'Hhhh…',
  ][heave % 4];

  String welcome(Orb o) => pick([
    'In you go, ${name(o)}.',
    'Welcome, ${name(o)}. Do not get comfortable.',
    'There. I need a new battery.',
  ]);

  String trust() => pick(const [
    'You have been good. I take it off.',
    'I trust you. Do not make me regret it.',
  ]);

  String thanks() => pick(const [
    'Oh. You… did it yourself. Thank you.',
    'Look at that. Manners.',
    'See? Was that so hard?',
  ]);

  String robbed() => pick(const [
    'HEY! I was holding that!',
    'Give it BACK.',
    'I had it! I HAD it!',
  ]);

  String warning(Orb o) => pick([
    'Don’t.',
    'Put ${name(o)} down. Slowly.',
    'I can see you.',
    'We talked about this.',
  ]);

  String relief() =>
      pick(const ['Good human.', 'Thank you. My heart. I mean, my pump.']);

  String ow() => pick(const [
    'OW! My good side!',
    'ERROR 404. Head not found.',
    'You hit a WORKER.',
  ]);

  String poked() => pick(const [
    'That tickles.',
    'I am working here.',
    'Do I poke YOU?',
    'Yes, I am real. Are you?',
    'Please use the other end.',
  ]);

  String shaken() => 'WHOA whoa whoa';

  String hello() => pick(const [
    'They stay IN the bucket. Simple.',
    'Nobody throws anything today. Good.',
    'I only have one job. Keep it that way.',
  ]);

  String proud(Orb o) => pick([
    '${name(o)}. Done! I am not crying. It is oil.',
    'You DID it. ${name(o)} is a star now.',
    'THAT is how they should leave the bucket.',
  ]);

  /// A quiet thought, often about a plan that was left alone for long.
  String thought(List<Orb> plans, Ambience sky, DateTime now) {
    if (sky.wonder case final wonder? when _random.nextDouble() < 0.6) {
      return pick([
        switch (wonder) {
          Wonder.ship => 'A ship in the sky. Normal.',
          Wonder.fish => 'Fish. On land. And they call ME strange.',
          Wonder.tram => 'We do not have a tram.',
          Wonder.deer => 'Deer, at this hour?',
          Wonder.cottage => 'That house was not there.',
          Wonder.cyclist => 'He goes nowhere. Every day.',
          Wonder.schoolKid => 'Is that a bird on his head?',
          Wonder.cityWalker => 'She is wearing the CITY.',
          _ => 'Did you see that too?',
        },
      ]);
    }
    Orb? dimmest;
    for (final o in plans) {
      if (dimmest == null || o.touchedAt.isBefore(dimmest.touchedAt)) {
        dimmest = o;
      }
    }
    final left = dimmest == null ? 0 : now.difference(dimmest.touchedAt).inDays;
    if (dimmest != null && left >= 3) {
      return pick([
        'Psst. ${name(dimmest)} misses you. $left days.',
        '${name(dimmest)} is getting dim. Just saying.',
        'If I had thumbs, I would start ${name(dimmest)} today.',
      ]);
    }
    if (plans.isEmpty) {
      return pick(const [
        'An empty bucket. My dream job.',
        'So clean. So sad.',
      ]);
    }
    return pick([
      'So quiet. I do not trust it.',
      'I counted them. ${plans.length}. All in.',
      'They snore, you know.',
      if (plans.length > 1)
        '${name(plans[_random.nextInt(plans.length)])} is my favourite. '
            'Do not tell the others.',
    ]);
  }
}
