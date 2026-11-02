import 'package:flutter_test/flutter_test.dart';
import 'package:reaction_duel/config/app_config.dart';
import 'package:reaction_duel/engine/clock.dart';
import 'package:reaction_duel/engine/duel_engine.dart';
import 'package:reaction_duel/engine/duel_settings.dart';
import 'package:reaction_duel/engine/duel_state.dart';
import 'package:reaction_duel/engine/rng.dart';
import 'package:reaction_duel/engine/signal_palette.dart';

DuelEngine _engine(FakeClock clock, {DuelSettings settings = const DuelSettings(), int seed = 7}) {
  return DuelEngine(clock: clock, rng: SeededRng(seed), settings: settings)..start();
}

/// Jumps the clock to each deadline until [phase] is reached.
void _runTo(DuelEngine engine, FakeClock clock, DuelPhase phase) {
  for (var i = 0; i < 32 && engine.state.phase != phase; i++) {
    final deadline = engine.nextDeadline;
    if (deadline == null) break;
    clock.set(deadline);
    engine.tick();
  }
  expect(engine.state.phase, phase);
}

Duration _ms(int ms) => Duration(milliseconds: ms);

void main() {
  group('round flow', () {
    test('ready → waiting after cooldown, input locked during cooldown', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      expect(engine.state.phase, DuelPhase.ready);
      expect(engine.nextDeadline, _ms(GameTiming.cooldownMs));

      engine.tap(Player.p1);
      expect(engine.state.phase, DuelPhase.ready);
      expect(engine.state.scores, [0, 0]);

      clock.advanceMs(GameTiming.cooldownMs - 1);
      engine.tick();
      expect(engine.state.phase, DuelPhase.ready);
      clock.advanceMs(1);
      engine.tick();
      expect(engine.state.phase, DuelPhase.waiting);
    });

    test('first valid tap after signal scores with correct ms', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      final signalAt = engine.state.signalAt!;
      expect(engine.state.orbColor, SignalColor.green);

      engine.tap(Player.p1, at: signalAt + _ms(243));
      clock.set(signalAt + _ms(243 + GameTiming.decisionBufferMs - 1));
      engine.tick();
      expect(engine.state.phase, DuelPhase.signal, reason: 'waits for the rival');
      clock.set(signalAt + _ms(243 + GameTiming.decisionBufferMs));
      engine.tick();

      expect(engine.state.phase, DuelPhase.scored);
      expect(engine.state.scores, [1, 0]);
      expect(engine.state.lastResult!.winner, Player.p1);
      expect(engine.state.lastResult!.winnerMs, 243);
      expect(engine.state.lastResult!.loserMs, isNull);
    });

    test('second tap with a higher on-screen ms resolves immediately and records loser ms', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      engine.tap(Player.p2, at: s + _ms(250));
      engine.tap(Player.p1, at: s + _ms(290));
      expect(engine.state.phase, DuelPhase.scored);
      expect(engine.state.lastResult!.winner, Player.p2);
      expect(engine.state.lastResult!.msFor(Player.p2), 250);
      expect(engine.state.lastResult!.msFor(Player.p1), 290);
    });

    test('loser tapping during cooldown is recorded but does not score', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + _ms(200));
      clock.set(s + _ms(200 + GameTiming.decisionBufferMs));
      engine.tick();
      engine.tap(Player.p2, at: s + _ms(330));
      expect(engine.state.scores, [1, 0]);
      expect(engine.state.lastResult!.loserMs, 330);
    });

    test('signal timeout → no contest, nobody scores', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      clock.set(s + _ms(GameTiming.signalTimeoutMs - 1));
      engine.tick();
      expect(engine.state.phase, DuelPhase.signal);
      clock.set(s + _ms(GameTiming.signalTimeoutMs));
      engine.tick();
      expect(engine.state.phase, DuelPhase.noContest);
      expect(engine.state.scores, [0, 0]);
    });

    test('after a round the next signal is at least result hold + min delay away', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      for (var round = 0; round < 20; round++) {
        _runTo(engine, clock, DuelPhase.signal);
        final s = engine.state.signalAt!;
        engine.tap(Player.p1, at: s + _ms(200));
        clock.set(s + _ms(200));
        engine.tick();
        final resolvedAt = clock.now();
        engine.updateSettings(engine.state.settings.copyWith(winScore: 99));
        _runTo(engine, clock, DuelPhase.waiting);
        final next = engine.plannedSignalAt!;
        expect(
          next - resolvedAt,
          greaterThanOrEqualTo(_ms(GameTiming.resultHoldMs + GameTiming.waitNormalMinMs)),
        );
      }
    });

    test('consecutive delays differ by the preset gap and stay in range', () {
      for (final preset in WaitPreset.values) {
        final clock = FakeClock();
        final engine = _engine(
          clock,
          settings: DuelSettings(wait: preset, winScore: 999),
          seed: preset.index + 11,
        );
        Duration? lastDelay;
        for (var round = 0; round < 60; round++) {
          _runTo(engine, clock, DuelPhase.waiting);
          final waitStart = clock.now();
          final delay = engine.plannedSignalAt! - waitStart;
          expect(delay, greaterThanOrEqualTo(_ms(preset.minMs)));
          expect(delay, lessThanOrEqualTo(_ms(preset.maxMs)));
          if (lastDelay != null) {
            expect(
              (delay - lastDelay).abs(),
              greaterThanOrEqualTo(_ms(preset.minGapMs) - const Duration(microseconds: 1)),
            );
          }
          lastDelay = delay;
          _runTo(engine, clock, DuelPhase.noContest);
        }
      }
    });
  });

  group('timing retune', () {
    test('wait presets: Short 1.2–2.5 s, Normal 2.0–3.5 s, Long 3.0–6.0 s', () {
      expect((WaitPreset.short.minMs, WaitPreset.short.maxMs), (1200, 2500));
      expect((WaitPreset.normal.minMs, WaitPreset.normal.maxMs), (2000, 3500));
      expect((WaitPreset.long.minMs, WaitPreset.long.maxMs), (3000, 6000));
      expect(WaitPreset.short.minGapMs, 400);
      expect(WaitPreset.normal.minGapMs, 400);
      expect(WaitPreset.long.minGapMs, 600);
    });

    test('delays spread over the whole range (not clustered)', () {
      for (final preset in WaitPreset.values) {
        final clock = FakeClock();
        final engine = _engine(
          clock,
          settings: DuelSettings(wait: preset, winScore: 999),
          seed: preset.index + 40,
        );
        final delays = <int>[];
        for (var round = 0; round < 200; round++) {
          _runTo(engine, clock, DuelPhase.waiting);
          delays.add((engine.plannedSignalAt! - clock.now()).inMilliseconds);
          _runTo(engine, clock, DuelPhase.noContest);
        }
        final span = preset.maxMs - preset.minMs;
        final lowQuarter = delays.where((d) => d < preset.minMs + span / 4).length;
        final highQuarter = delays.where((d) => d > preset.maxMs - span / 4).length;
        expect(lowQuarter, greaterThan(20), reason: '$preset');
        expect(highQuarter, greaterThan(20), reason: '$preset');
      }
    });

    test('result is held for resultHoldMs with input locked, then neutral waiting', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: const DuelSettings(winScore: 99));
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + _ms(240));
      clock.set(s + _ms(240 + GameTiming.decisionBufferMs));
      engine.tick();
      expect(engine.state.phase, DuelPhase.scored);
      final resolvedAt = clock.now();
      expect(engine.nextDeadline, resolvedAt + _ms(GameTiming.resultHoldMs));
      expect(engine.state.inputLocked, isTrue);

      clock.set(resolvedAt + _ms(GameTiming.resultHoldMs - 1));
      engine.tick();
      engine.tap(Player.p1);
      engine.tap(Player.p2);
      expect(engine.state.phase, DuelPhase.scored);
      expect(engine.state.scores, [1, 0]);
      expect(engine.state.lastResult!.winner, Player.p1);

      clock.set(resolvedAt + _ms(GameTiming.resultHoldMs));
      engine.tick();
      expect(engine.state.phase, DuelPhase.waiting);
      expect(engine.state.lastResult, isNull);
      expect(engine.state.orbColor, isNull);
    });

    test('foul result is held too, and taps during the hold are ignored', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: const DuelSettings(winScore: 99));
      _runTo(engine, clock, DuelPhase.waiting);
      engine.tap(Player.p2);
      expect(engine.state.phase, DuelPhase.foul);
      final at = clock.now();
      expect(engine.nextDeadline, at + _ms(GameTiming.resultHoldMs));
      engine.tap(Player.p2);
      engine.tap(Player.p1);
      expect(engine.state.scores, [1, 0]);
      expect(engine.state.stats[Player.p2.index].fouls, 1);
    });

    test('a pending valid tap notifies listeners so the host reschedules', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      expect(engine.nextDeadline, s + _ms(GameTiming.signalTimeoutMs));
      var calls = 0;
      engine.addListener(() => calls++);
      engine.tap(Player.p1, at: s + _ms(250));
      expect(calls, 1);
      expect(
        engine.nextDeadline,
        s + _ms(250 + GameTiming.decisionBufferMs),
      );
    });
  });

  group('rng seeding', () {
    test('default engine seeds from entropy: engines get different sequences', () {
      List<Duration> delays(DuelEngine engine, FakeClock clock) {
        final out = <Duration>[];
        for (var i = 0; i < 6; i++) {
          _runTo(engine, clock, DuelPhase.waiting);
          out.add(engine.plannedSignalAt! - clock.now());
          _runTo(engine, clock, DuelPhase.noContest);
        }
        return out;
      }

      final seeds = <int?>{};
      final sequences = <String>{};
      for (var i = 0; i < 5; i++) {
        final clock = FakeClock();
        final engine = DuelEngine(
          clock: clock,
          settings: const DuelSettings(winScore: 99),
        )..start();
        seeds.add(engine.seed);
        sequences.add(delays(engine, clock).join(','));
      }
      expect(seeds.contains(null), isFalse);
      expect(seeds.length, 5);
      expect(sequences.length, 5);
    });

    test('a fixed seed reproduces the same delays (tests / screenshots)', () {
      String run() {
        final clock = FakeClock();
        final engine = _engine(clock, settings: const DuelSettings(winScore: 99), seed: 21);
        final out = <Duration>[];
        for (var i = 0; i < 6; i++) {
          _runTo(engine, clock, DuelPhase.waiting);
          out.add(engine.plannedSignalAt! - clock.now());
          _runTo(engine, clock, DuelPhase.noContest);
        }
        return out.join(',');
      }

      expect(run(), run());
    });

    test('SeededRng.entropy yields distinct seeds', () {
      final seeds = {for (var i = 0; i < 20; i++) SeededRng.entropy().seed};
      expect(seeds.length, greaterThan(18));
    });
  });

  group('fouls and penalties', () {
    test('early tap: opponent +1 (default)', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.waiting);
      engine.tap(Player.p1);
      expect(engine.state.phase, DuelPhase.foul);
      expect(engine.state.scores, [0, 1]);
      expect(engine.state.lastResult!.foulBy, Player.p1);
      expect(engine.state.lastResult!.reason, FoulReason.early);
      expect(engine.state.statsOf(Player.p1).fouls, 1);
    });

    test('both early: only the first is a foul, second is ignored', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.waiting);
      engine.tap(Player.p2);
      engine.tap(Player.p1);
      expect(engine.state.scores, [1, 0]);
      expect(engine.state.statsOf(Player.p1).fouls, 0);
    });

    test('self −1 never goes below zero', () {
      final clock = FakeClock();
      final engine = _engine(
        clock,
        settings: const DuelSettings(penalty: FoulPenalty.selfMinusOne),
      );
      _runTo(engine, clock, DuelPhase.waiting);
      engine.tap(Player.p1);
      expect(engine.state.scores, [0, 0]);

      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + _ms(300));
      engine.tap(Player.p2, at: s + _ms(400));
      expect(engine.state.scores, [1, 0]);

      _runTo(engine, clock, DuelPhase.waiting);
      engine.tap(Player.p1);
      expect(engine.state.scores, [0, 0]);
    });

    test('round loss only: no score change', () {
      final clock = FakeClock();
      final engine = _engine(
        clock,
        settings: const DuelSettings(penalty: FoulPenalty.roundLossOnly),
      );
      _runTo(engine, clock, DuelPhase.waiting);
      engine.tap(Player.p2);
      expect(engine.state.phase, DuelPhase.foul);
      expect(engine.state.scores, [0, 0]);
      expect(engine.state.lastResult!.winner, isNull);
    });

    test('tap before the signal frame (negative reaction) is early', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      engine.tap(Player.p1, at: engine.state.signalAt! - _ms(5));
      expect(engine.state.phase, DuelPhase.foul);
      expect(engine.state.lastResult!.reason, FoulReason.early);
    });
  });

  group('guess guard', () {
    test('< 80 ms after signal is a guess foul when enabled', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      engine.tap(Player.p2, at: engine.state.signalAt! + _ms(GameTiming.guessThresholdMs - 1));
      expect(engine.state.phase, DuelPhase.foul);
      expect(engine.state.lastResult!.reason, FoulReason.guess);
      expect(engine.state.scores, [1, 0]);
    });

    test('exactly 80 ms is valid', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      engine.tap(Player.p2, at: s + _ms(GameTiming.guessThresholdMs));
      clock.set(s + _ms(200));
      engine.tick();
      expect(engine.state.phase, DuelPhase.scored);
      expect(engine.state.scores, [0, 1]);
    });

    test('disabled guard accepts fast taps', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: const DuelSettings(guessGuard: false));
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + _ms(40));
      clock.set(s + _ms(40 + GameTiming.decisionBufferMs));
      engine.tick();
      expect(engine.state.phase, DuelPhase.scored);
      expect(engine.state.lastResult!.winnerMs, 40);
    });
  });

  group('tie', () {
    test('two taps with the same on-screen ms → tie, no points, round repeats', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      final roundBefore = engine.state.round;
      engine.tap(Player.p1, at: s + _ms(220));
      engine.tap(Player.p2, at: s + _ms(220) + const Duration(microseconds: 600));
      expect(engine.state.phase, DuelPhase.tie);
      expect(engine.state.scores, [0, 0]);
      _runTo(engine, clock, DuelPhase.waiting);
      expect(engine.state.round, roundBefore + 1);
    });

    test('1 ms apart on screen is not a tie: lower wins', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + _ms(220));
      engine.tap(Player.p2, at: s + _ms(221));
      expect(engine.state.phase, DuelPhase.scored);
      expect(engine.state.lastResult!.winner, Player.p1);
    });
  });

  group('target color mode', () {
    DuelSettings target({bool cb = false}) => DuelSettings(
      mode: DuelMode.targetColor,
      target: SignalColor.blue,
      colorBlind: cb,
      winScore: 999,
    );

    test('decoys are far from target, short, and signal ≥ 0.8 s after last', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: target(), seed: 3);
      var sawDecoy = false;
      for (var round = 0; round < 40; round++) {
        _runTo(engine, clock, DuelPhase.waiting);
        final decoys = engine.plannedDecoys;
        expect(decoys.length, lessThanOrEqualTo(GameTiming.maxDecoys));
        for (final d in decoys) {
          sawDecoy = true;
          expect(d.color, isNot(SignalColor.blue));
          expect(
            SignalPalette.distance(d.color, SignalColor.blue, colorBlind: false),
            greaterThanOrEqualTo(GameRules.decoyMinDistance),
          );
          final len = d.end - d.start;
          expect(len, greaterThanOrEqualTo(_ms(GameTiming.decoyMinMs)));
          expect(len, lessThanOrEqualTo(_ms(GameTiming.decoyMaxMs)));
        }
        if (decoys.isNotEmpty) {
          expect(
            engine.plannedSignalAt! - decoys.last.end,
            greaterThanOrEqualTo(_ms(GameTiming.postDecoyMinMs)),
          );
        }
        _runTo(engine, clock, DuelPhase.noContest);
      }
      expect(sawDecoy, isTrue);
    });

    test('tapping on a decoy is a foul; tapping on target scores', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: target(), seed: 3);
      var checkedDecoy = false;
      for (var round = 0; round < 20 && !checkedDecoy; round++) {
        _runTo(engine, clock, DuelPhase.waiting);
        if (engine.plannedDecoys.isEmpty) {
          _runTo(engine, clock, DuelPhase.noContest);
          continue;
        }
        _runTo(engine, clock, DuelPhase.decoy);
        expect(engine.state.orbColor, isNot(SignalColor.blue));
        engine.tap(Player.p1);
        expect(engine.state.phase, DuelPhase.foul);
        expect(engine.state.lastResult!.reason, FoulReason.decoy);
        expect(engine.state.scoreOf(Player.p2), 1);
        checkedDecoy = true;
      }
      expect(checkedDecoy, isTrue);

      _runTo(engine, clock, DuelPhase.signal);
      expect(engine.state.orbColor, SignalColor.blue);
      engine.tap(Player.p1, at: engine.state.signalAt! + _ms(300));
      engine.tap(Player.p2, at: engine.state.signalAt! + _ms(320));
      expect(engine.state.phase, DuelPhase.scored);
      expect(engine.state.lastResult!.winner, Player.p1);
    });

    test('color-blind mode uses CB palette with shapes', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: target(cb: true), seed: 5);
      expect(engine.state.settings.effectiveTarget, SignalColor.cbBlue);
      for (var round = 0; round < 20; round++) {
        _runTo(engine, clock, DuelPhase.waiting);
        for (final d in engine.plannedDecoys) {
          expect(SignalPalette.colorBlind, contains(d.color));
          expect(d.shape, isNot(SignalShape.circle));
          expect(
            SignalPalette.distance(d.color, SignalColor.cbBlue, colorBlind: true),
            greaterThanOrEqualTo(GameRules.decoyMinDistance),
          );
        }
        _runTo(engine, clock, DuelPhase.signal);
        expect(engine.state.orbShape, SignalShape.circle);
        _runTo(engine, clock, DuelPhase.noContest);
      }
    });

    test('every standard target has at least one valid decoy', () {
      for (final cb in [false, true]) {
        for (final t in SignalPalette.forMode(colorBlind: cb)) {
          expect(SignalPalette.decoysFor(t, colorBlind: cb), isNotEmpty);
        }
      }
    });
  });

  group('match', () {
    test('reaching win score ends the match; rematch resets', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: const DuelSettings(winScore: 3));
      for (var i = 0; i < 3; i++) {
        _runTo(engine, clock, DuelPhase.signal);
        final s = engine.state.signalAt!;
        engine.tap(Player.p2, at: s + _ms(200 + i * 10));
        engine.tap(Player.p1, at: s + _ms(300));
      }
      expect(engine.state.phase, DuelPhase.matchOver);
      expect(engine.state.matchWinner, Player.p2);
      expect(engine.state.scores, [0, 3]);
      expect(engine.state.statsOf(Player.p2).bestMs, 200);
      expect(engine.state.statsOf(Player.p2).averageMs, 210);
      expect(engine.nextDeadline, isNull);

      engine.tap(Player.p1);
      expect(engine.state.scores, [0, 3]);

      engine.rematch();
      expect(engine.state.phase, DuelPhase.ready);
      expect(engine.state.scores, [0, 0]);
      expect(engine.state.matchWinner, isNull);
    });

    test('foul can win the match for the opponent', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: const DuelSettings(winScore: 1));
      _runTo(engine, clock, DuelPhase.waiting);
      engine.tap(Player.p1);
      expect(engine.state.phase, DuelPhase.matchOver);
      expect(engine.state.matchWinner, Player.p2);
    });

    test('win score 1/3/5/7/10 all work', () {
      for (final target in GameRules.winScores) {
        final clock = FakeClock();
        final engine = _engine(clock, settings: DuelSettings(winScore: target));
        for (var i = 0; i < target; i++) {
          expect(engine.state.phase, isNot(DuelPhase.matchOver));
          _runTo(engine, clock, DuelPhase.waiting);
          engine.tap(Player.p2);
        }
        expect(engine.state.phase, DuelPhase.matchOver);
        expect(engine.state.scores, [target, 0]);
      }
    });

    test('pause cancels the round; resume starts a fresh cooldown', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      engine.pause();
      expect(engine.state.phase, DuelPhase.paused);
      expect(engine.nextDeadline, isNull);
      engine.tap(Player.p1);
      expect(engine.state.scores, [0, 0]);

      clock.advanceMs(10000);
      engine.resume();
      expect(engine.state.phase, DuelPhase.ready);
      expect(engine.nextDeadline, clock.now() + _ms(GameTiming.cooldownMs));
    });
  });

  group('one tap per player per round', () {
    test('repeated early taps are ignored; mark lock resets next round', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: const DuelSettings(winScore: 99));
      _runTo(engine, clock, DuelPhase.waiting);

      expect(engine.tap(Player.p1), isTrue);
      expect(engine.state.phase, DuelPhase.foul);
      expect(engine.state.hasTapped(Player.p1), isTrue);
      expect(engine.state.hasTapped(Player.p2), isFalse);
      expect(engine.state.scores, [0, 1]);
      expect(engine.state.statsOf(Player.p1).fouls, 1);

      expect(engine.tap(Player.p1), isFalse);
      expect(engine.tap(Player.p1), isFalse);
      expect(engine.state.scores, [0, 1]);
      expect(engine.state.statsOf(Player.p1).fouls, 1);
      expect(engine.state.lastResult!.foulBy, Player.p1);

      _runTo(engine, clock, DuelPhase.waiting);
      expect(engine.state.hasTapped(Player.p1), isFalse);
      expect(engine.state.hasTapped(Player.p2), isFalse);

      expect(engine.tap(Player.p1), isTrue);
      expect(engine.state.scores, [0, 2]);
      expect(engine.state.statsOf(Player.p1).fouls, 2);
    });

    test('repeated taps after GO by the same player are ignored', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: const DuelSettings(winScore: 99));
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;

      expect(engine.tap(Player.p1, at: s + _ms(200)), isTrue);
      expect(engine.state.hasTapped(Player.p1), isTrue);
      expect(engine.state.phase, DuelPhase.signal);

      expect(engine.tap(Player.p1, at: s + _ms(250)), isFalse);
      expect(engine.tap(Player.p1, at: s + _ms(280)), isFalse);
      expect(engine.state.phase, DuelPhase.signal);
      expect(engine.state.scores, [0, 0]);

      clock.set(s + _ms(200 + GameTiming.decisionBufferMs));
      engine.tick();
      expect(engine.state.phase, DuelPhase.scored);
      expect(engine.state.scores, [1, 0]);
      expect(engine.state.lastResult!.winnerMs, 200);
      expect(engine.state.lastResult!.loserMs, isNull);

      expect(engine.tap(Player.p1, at: s + _ms(400)), isFalse);
      expect(engine.state.scores, [1, 0]);
    });

    test('other player still plays that round after the first is locked', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: const DuelSettings(winScore: 99));
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;

      expect(engine.tap(Player.p1, at: s + _ms(220)), isTrue);
      expect(engine.state.hasTapped(Player.p1), isTrue);
      expect(engine.state.hasTapped(Player.p2), isFalse);

      expect(engine.tap(Player.p2, at: s + _ms(310)), isTrue);
      expect(engine.state.phase, DuelPhase.scored);
      expect(engine.state.hasTapped(Player.p2), isTrue);
      expect(engine.state.lastResult!.winner, Player.p1);
      expect(engine.state.lastResult!.msFor(Player.p2), 310);

      expect(engine.tap(Player.p2, at: s + _ms(400)), isFalse);
      expect(engine.state.lastResult!.msFor(Player.p2), 310);
    });

    test('early lock on one side does not lock the other next round', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: const DuelSettings(winScore: 99));
      _runTo(engine, clock, DuelPhase.waiting);
      engine.tap(Player.p1);
      expect(engine.state.hasTapped(Player.p2), isFalse);

      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      expect(engine.state.hasTapped(Player.p1), isFalse);
      expect(engine.state.hasTapped(Player.p2), isFalse);
      expect(engine.tap(Player.p2, at: s + _ms(240)), isTrue);
      clock.set(s + _ms(240 + GameTiming.decisionBufferMs));
      engine.tick();
      expect(engine.state.phase, DuelPhase.scored);
      expect(engine.state.scores, [0, 2]);
      expect(engine.state.lastResult!.winner, Player.p2);
    });
  });

  group('tie rule: on-screen ms', () {
    Duration us(int micros) => Duration(microseconds: micros);

    test('reactionMs truncates: 248.1 and 248.9 both read 248', () {
      expect(reactionMs(us(248100)), 248);
      expect(reactionMs(us(248900)), 248);
      expect(reactionMs(us(249000)), 249);
    });

    test('248.1 vs 248.9 ms → tie (same on-screen ms), both times kept', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + us(248100));
      engine.tap(Player.p2, at: s + us(248900));
      expect(engine.state.phase, DuelPhase.tie);
      expect(engine.state.scores, [0, 0]);
      expect(engine.state.lastResult!.msFor(Player.p1), 248);
      expect(engine.state.lastResult!.msFor(Player.p2), 248);
    });

    test('248 vs 249 → lower wins, even when the slower tap arrives first', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      engine.tap(Player.p2, at: s + us(249000));
      engine.tap(Player.p1, at: s + us(248999));
      expect(engine.state.phase, DuelPhase.scored);
      expect(engine.state.lastResult!.winner, Player.p1);
      expect(engine.state.lastResult!.msFor(Player.p1), 248);
      expect(engine.state.lastResult!.msFor(Player.p2), 249);
    });
  });

  group('decision buffer (late-delivered rival tap)', () {
    test('rival tap delivered inside the buffer with an earlier timestamp wins', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      // P1's event arrives first (at 252 ms on the clock)…
      clock.set(s + _ms(252));
      engine.tap(Player.p1, at: s + _ms(250));
      expect(engine.nextDeadline, s + _ms(252 + GameTiming.decisionBufferMs));
      // …P2 actually touched earlier but the OS delivered it 30 ms later.
      clock.set(s + _ms(282));
      engine.tick();
      expect(engine.state.phase, DuelPhase.signal);
      engine.tap(Player.p2, at: s + _ms(245));
      expect(engine.state.phase, DuelPhase.scored);
      expect(engine.state.lastResult!.winner, Player.p2);
      expect(engine.state.scores, [0, 1]);
    });

    test('equal-ms rival tap delivered inside the buffer → tie, not a loss', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      clock.set(s + _ms(250));
      engine.tap(Player.p1, at: s + const Duration(microseconds: 248200));
      clock.set(s + _ms(270));
      engine.tap(Player.p2, at: s + const Duration(microseconds: 248700));
      expect(engine.state.phase, DuelPhase.tie);
      expect(engine.state.scores, [0, 0]);
    });

    test('lone tapper still wins once the buffer passes (rival never taps)', () {
      final clock = FakeClock();
      final engine = _engine(clock);
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      clock.set(s + _ms(2990));
      engine.tap(Player.p1, at: s + _ms(2990));
      clock.set(s + _ms(GameTiming.signalTimeoutMs));
      engine.tick();
      expect(engine.state.phase, DuelPhase.signal);
      clock.set(s + _ms(2990 + GameTiming.decisionBufferMs));
      engine.tick();
      expect(engine.state.phase, DuelPhase.scored);
      expect(engine.state.lastResult!.winner, Player.p1);
      expect(engine.state.lastResult!.loserMs, isNull);
    });

    test('tap delivered after the decision with equal ms turns the point into a tie', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: const DuelSettings(winScore: 99));
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + const Duration(microseconds: 248100));
      clock.set(engine.nextDeadline!);
      engine.tick();
      expect(engine.state.scores, [1, 0]);
      engine.tap(Player.p2, at: s + const Duration(microseconds: 248900));
      expect(engine.state.phase, DuelPhase.tie);
      expect(engine.state.scores, [0, 0]);
      expect(engine.state.statsOf(Player.p1).reactions, isEmpty);
      expect(engine.state.rounds.single.outcome, RoundOutcome.tie);
      expect(engine.state.rounds.single.p1Ms, 248);
      expect(engine.state.rounds.single.p2Ms, 248);
    });

    test('tap delivered after the decision with an earlier ms takes the point', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: const DuelSettings(winScore: 1));
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + _ms(250));
      clock.set(engine.nextDeadline!);
      engine.tick();
      expect(engine.state.phase, DuelPhase.matchOver);
      expect(engine.state.matchWinner, Player.p1);
      engine.tap(Player.p2, at: s + _ms(230));
      expect(engine.state.phase, DuelPhase.matchOver);
      expect(engine.state.matchWinner, Player.p2);
      expect(engine.state.scores, [0, 1]);
      expect(engine.state.lastResult!.winnerMs, 230);
      expect(engine.state.lastResult!.loserMs, 250);
      expect(engine.state.rounds.single.winner, Player.p2);
    });
  });

  group('round history', () {
    test('records wins, ties, fouls and no-contests in order', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: const DuelSettings(winScore: 3));

      // 1: P1 wins 245 vs 312.
      _runTo(engine, clock, DuelPhase.signal);
      var s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + _ms(245));
      engine.tap(Player.p2, at: s + _ms(312));

      // 2: tie at 248.
      _runTo(engine, clock, DuelPhase.signal);
      s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + const Duration(microseconds: 248100));
      engine.tap(Player.p2, at: s + const Duration(microseconds: 248900));
      expect(engine.state.phase, DuelPhase.tie);

      // 3: P2 taps early → P1 +1.
      _runTo(engine, clock, DuelPhase.waiting);
      engine.tap(Player.p2);

      // 4: nobody taps.
      _runTo(engine, clock, DuelPhase.signal);
      s = engine.state.signalAt!;
      clock.set(s + _ms(GameTiming.signalTimeoutMs));
      engine.tick();
      expect(engine.state.phase, DuelPhase.noContest);

      // 5: P1 alone → match over 3-0.
      _runTo(engine, clock, DuelPhase.signal);
      s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + _ms(260));
      clock.set(engine.nextDeadline!);
      engine.tick();
      expect(engine.state.phase, DuelPhase.matchOver);

      final r = engine.state.rounds;
      expect(r.map((e) => e.number), [1, 2, 3, 4, 5]);
      expect(r.map((e) => e.outcome), [
        RoundOutcome.scored,
        RoundOutcome.tie,
        RoundOutcome.foul,
        RoundOutcome.noContest,
        RoundOutcome.scored,
      ]);
      expect([r[0].winner, r[0].p1Ms, r[0].p2Ms], [Player.p1, 245, 312]);
      expect([r[1].winner, r[1].p1Ms, r[1].p2Ms], [null, 248, 248]);
      expect([r[2].winner, r[2].foulBy, r[2].reason], [Player.p1, Player.p2, FoulReason.early]);
      expect([r[3].winner, r[3].p1Ms, r[3].p2Ms], [null, null, null]);
      expect([r[4].winner, r[4].p1Ms, r[4].p2Ms], [Player.p1, 260, null]);

      engine.rematch();
      expect(engine.state.rounds, isEmpty);
    });

    test('loser ms recorded after the decision updates that round', () {
      final clock = FakeClock();
      final engine = _engine(clock, settings: const DuelSettings(winScore: 99));
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + _ms(200));
      clock.set(engine.nextDeadline!);
      engine.tick();
      expect(engine.state.rounds.single.p2Ms, isNull);
      engine.tap(Player.p2, at: s + _ms(330));
      expect(engine.state.rounds.single.p2Ms, 330);
      expect(engine.state.rounds.single.winner, Player.p1);
    });
  });
}
