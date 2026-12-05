import 'package:aru_mobile_kit/aru_mobile_kit.dart'
    show AnalyticsSink, AruAnalytics;
import 'package:flutter_test/flutter_test.dart';
import 'package:reaction_duel/analytics/analytics_events.dart';
import 'package:reaction_duel/analytics/analytics_service.dart';
import 'package:reaction_duel/analytics/match_analytics.dart';
import 'package:reaction_duel/config/app_config.dart';
import 'package:reaction_duel/engine/clock.dart';
import 'package:reaction_duel/engine/duel_engine.dart';
import 'package:reaction_duel/engine/duel_settings.dart';
import 'package:reaction_duel/engine/duel_state.dart';
import 'package:reaction_duel/engine/rng.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecordedEvent {
  RecordedEvent(this.name, this.params);
  final String name;
  final Map<String, Object> params;
  @override
  String toString() => '$name $params';
}

class FakeSink implements AnalyticsSink {
  final events = <RecordedEvent>[];
  String? userId;
  final props = <String, String>{};
  bool fail = false;

  @override
  Future<void> logEvent(String name, Map<String, Object> params) async {
    if (fail) throw StateError('network down');
    events.add(RecordedEvent(name, params));
  }

  @override
  Future<void> setUserId(String id) async => userId = id;

  @override
  Future<void> setUserProperty(String name, String value) async => props[name] = value;

  List<RecordedEvent> named(String name) => events.where((e) => e.name == name).toList();
}

/// Sends run on a later event-loop turn.
Future<void> _drain() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Duration _ms(int ms) => Duration(milliseconds: ms);

void _runTo(DuelEngine engine, FakeClock clock, DuelPhase phase) {
  for (var i = 0; i < 32 && engine.state.phase != phase; i++) {
    final deadline = engine.nextDeadline;
    if (deadline == null) break;
    clock.set(deadline);
    engine.tick();
  }
  expect(engine.state.phase, phase);
}

/// Engine + tracker wired like DuelScreen does it.
(DuelEngine, FakeClock, MatchAnalytics) _match(AnalyticsService service, DuelSettings settings) {
  final clock = FakeClock();
  final engine = DuelEngine(clock: clock, rng: SeededRng(7), settings: settings)..start();
  final tracker = MatchAnalytics(service);
  tracker.matchStarted(engine.state.settings, trigger: AnalyticsValues.triggerNew);
  engine.addListener(() => tracker.onState(engine.state));
  return (engine, clock, tracker);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('without Firebase config', () {
    test('start never throws, stays disabled, every log is a silent no-op', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = AnalyticsService();
      await service.start(prefs, connect: () async => throw StateError('no google-services.json'));
      expect(service.isEnabled, isFalse);
      expect(service.deviceId, isNotNull, reason: 'counters work without Firebase');
      expect(service.openCount, 1);
      service.logEvent(AnalyticsEvents.matchStart, {'x': 1});
      service.logSettingsOpen();
      service.logHowToPlayOpen(source: AnalyticsValues.sourceHome);
      service.logSettingsChange(AnalyticsValues.settingColorBlind, 'on');
      expect(service.nextMatchNumber(), 1);
      await _drain();
    });

    test('logs before start (Firebase not ready) are dropped, not queued', () async {
      final prefs = await SharedPreferences.getInstance();
      final sink = FakeSink();
      final service = AnalyticsService();
      service.logEvent(AnalyticsEvents.settingsOpen, {'source': 'home'});
      await service.start(prefs, connect: () async => sink);
      await _drain();
      expect(sink.events.map((e) => e.name), [AnalyticsEvents.appOpen]);
    });

    test('a failing send is swallowed', () async {
      final sink = FakeSink()..fail = true;
      final service = AnalyticsService(AruAnalytics(sink));
      expect(() => service.logEvent('match_start', {'a': 1}), returnsNormally);
      await _drain();
      expect(sink.events, isEmpty);
    });

    test('a full match with the global no-op instance does not throw', () async {
      final (engine, clock, tracker) = _match(AnalyticsService(), const DuelSettings(winScore: 1));
      _runTo(engine, clock, DuelPhase.signal);
      engine.tap(Player.p1, at: engine.state.signalAt! + _ms(200));
      clock.set(engine.nextDeadline!);
      engine.tick();
      tracker.matchEnded(engine.state);
      tracker.endChoice(AnalyticsValues.choiceHome);
      await _drain();
    });
  });

  group('app_open / device id', () {
    test('sets user id + property, counts opens per device', () async {
      final prefs = await SharedPreferences.getInstance();
      final sink = FakeSink();
      final first = AnalyticsService();
      await first.start(prefs, connect: () async => sink);
      await _drain();
      final id = first.deviceId!;
      expect(
        id,
        matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')),
      );
      expect(sink.userId, id);
      expect(sink.events.single.params, {'open_count': 1});

      final sink2 = FakeSink();
      final second = AnalyticsService();
      await second.start(prefs, connect: () async => sink2);
      await _drain();
      expect(second.deviceId, id);
      expect(sink2.events.single.params['open_count'], 2);
    });
  });

  test('sanitizer enforces GA4 limits', () {
    final raw = <String, Object?>{
      'a' * 50: 'v',
      'nullable': null,
      'flag': true,
      'long': 'x' * 150,
      for (var i = 0; i < 30; i++) 'p$i': i,
    };
    final out = AnalyticsService.sanitizeParams(raw);
    expect(out.length, AnalyticsLimits.maxParams);
    expect(out.containsKey('a' * 40), isTrue);
    expect(out.containsKey('nullable'), isFalse);
    expect(out['flag'], 1);
    expect((out['long']! as String).length, 100);
  });

  test('every event and param name fits the 40-char limit', () {
    const names = [
      AnalyticsEvents.appOpen,
      AnalyticsEvents.matchStart,
      AnalyticsEvents.roundEnd,
      AnalyticsEvents.matchEnd,
      AnalyticsEvents.matchQuit,
      AnalyticsEvents.matchEndChoice,
      AnalyticsEvents.settingsOpen,
      AnalyticsEvents.howToPlayOpen,
      AnalyticsEvents.settingsChange,
    ];
    for (final n in names) {
      expect(n.length, lessThanOrEqualTo(40));
      expect(n, matches(RegExp(r'^[a-z][a-z0-9_]*$')));
    }
  });

  group('match sequence', () {
    test('tie, win with late loser tap, foul → one round_end each, then one match_end', () async {
      final sink = FakeSink();
      final service = AnalyticsService(AruAnalytics(sink));
      final (engine, clock, tracker) = _match(
        service,
        const DuelSettings(winScore: 2, penalty: FoulPenalty.opponentPlusOne),
      );

      // Round 1: same on-screen ms (248.2 vs 248.7) → tie.
      _runTo(engine, clock, DuelPhase.signal);
      var s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + const Duration(microseconds: 248200));
      engine.tap(Player.p2, at: s + const Duration(microseconds: 248700));
      expect(engine.state.phase, DuelPhase.tie);
      await _drain();
      expect(sink.named(AnalyticsEvents.roundEnd), isEmpty, reason: 'not settled yet');

      // Round 2: p1 wins alone, p2's slower tap arrives during the result hold.
      _runTo(engine, clock, DuelPhase.signal);
      await _drain();
      expect(sink.named(AnalyticsEvents.roundEnd), hasLength(1));
      s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + _ms(243));
      clock.set(engine.nextDeadline!);
      engine.tick();
      expect(engine.state.phase, DuelPhase.scored);
      clock.set(s + _ms(400));
      engine.tap(Player.p2, at: s + _ms(310));
      await _drain();
      expect(sink.named(AnalyticsEvents.roundEnd), hasLength(1));

      // Round 3: p2 taps during waiting → foul, p1 +1 → 2-0, match over.
      _runTo(engine, clock, DuelPhase.waiting);
      engine.tap(Player.p2);
      expect(engine.state.phase, DuelPhase.matchOver);
      await _drain();
      expect(
        sink.named(AnalyticsEvents.roundEnd),
        hasLength(2),
        reason: 'deciding round waits for the end card',
      );

      tracker.matchEnded(engine.state);
      tracker.matchEnded(engine.state); // second call must not duplicate
      tracker.endChoice(AnalyticsValues.choiceRematch);
      await _drain();

      expect(sink.events.map((e) => e.name), [
        'match_start',
        'round_end',
        'round_end',
        'round_end',
        'match_end',
        'match_end_choice',
      ]);
      final start = sink.events[0].params;
      expect(start, {
        'match_number': 1,
        'trigger': 'new',
        'win_score': 2,
        'mode': 'classic',
        'foul_penalty': 'opponentPlusOne',
      });
      final rounds = sink.named(AnalyticsEvents.roundEnd).map((e) => e.params).toList();
      expect(rounds[0], {
        'match_number': 1,
        'round': 1,
        'outcome': 'tie',
        'winner': 'none',
        'p1_ms': 248,
        'p2_ms': 248,
        'score_p1': 0,
        'score_p2': 0,
      });
      expect(rounds[1], {
        'match_number': 1,
        'round': 2,
        'outcome': 'win',
        'winner': 'p1',
        'p1_ms': 243,
        'p2_ms': 310,
        'score_p1': 1,
        'score_p2': 0,
      });
      expect(rounds[2], {
        'match_number': 1,
        'round': 3,
        'outcome': 'foul',
        'winner': 'p1',
        'foul_player': 'p2',
        'foul_reason': 'early',
        'score_p1': 2,
        'score_p2': 0,
      });
      expect(sink.named(AnalyticsEvents.matchEnd).single.params, {
        'match_number': 1,
        'winner': 'p1',
        'score': '2-0',
        'score_p1': 2,
        'score_p2': 0,
        'rounds': 3,
        'ties': 0 + 1,
        'fouls': 1,
        'no_contests': 0,
        'p1_best_ms': 243,
        'p1_avg_ms': 243,
        'p2_best_ms': 310,
        'p2_avg_ms': 310,
        'win_score': 2,
        'mode': 'classic',
      });
      expect(sink.events.last.params, {'match_number': 1, 'choice': 'rematch'});
    });

    test('late-tap correction (win → tie) sends the round once, with the final outcome', () async {
      final sink = FakeSink();
      final (engine, clock, _) =
          _match(AnalyticsService(AruAnalytics(sink)), const DuelSettings(winScore: 3));
      _runTo(engine, clock, DuelPhase.signal);
      final s = engine.state.signalAt!;
      engine.tap(Player.p1, at: s + _ms(250));
      clock.set(engine.nextDeadline!);
      engine.tick();
      expect(engine.state.lastResult!.winner, Player.p1);
      // p2 actually touched in the same ms; the OS delivered it late.
      clock.set(s + _ms(250 + GameTiming.decisionBufferMs + 30));
      engine.tap(Player.p2, at: s + const Duration(microseconds: 250600));
      expect(engine.state.phase, DuelPhase.tie);
      _runTo(engine, clock, DuelPhase.waiting);
      await _drain();
      final rounds = sink.named(AnalyticsEvents.roundEnd);
      expect(rounds, hasLength(1));
      expect(rounds.single.params['outcome'], 'tie');
      expect(rounds.single.params['score_p1'], 0);
    });

    test(
      'no-contest round and pause → quit flushes rounds, then match_quit, no match_end',
      () async {
        final sink = FakeSink();
        final (engine, clock, tracker) =
            _match(AnalyticsService(AruAnalytics(sink)), const DuelSettings());
        _runTo(engine, clock, DuelPhase.signal);
        clock.set(engine.nextDeadline!); // signal timeout, nobody tapped
        engine.tick();
        expect(engine.state.phase, DuelPhase.noContest);
        engine.pause();
        tracker.matchQuit(engine.state, from: AnalyticsValues.fromHome);
        tracker.matchEnded(engine.state);
        await _drain();
        expect(sink.events.map((e) => e.name), ['match_start', 'round_end', 'match_quit']);
        expect(sink.events[1].params, {
          'match_number': 1,
          'round': 1,
          'outcome': 'no_contest',
          'winner': 'none',
          'score_p1': 0,
          'score_p2': 0,
        });
        expect(sink.events[2].params, {
          'match_number': 1,
          'round': 1,
          'score': '0-0',
          'score_p1': 0,
          'score_p2': 0,
          'from': 'home',
        });
      },
    );

    test('match_number counts per device across matches', () async {
      SharedPreferences.setMockInitialValues({AnalyticsService.prefsMatchCount: 4});
      final prefs = await SharedPreferences.getInstance();
      final sink = FakeSink();
      final service = AnalyticsService();
      await service.start(prefs, connect: () async => sink);
      final tracker = MatchAnalytics(service);
      tracker.matchStarted(const DuelSettings(), trigger: AnalyticsValues.triggerNew);
      tracker.matchStarted(const DuelSettings(), trigger: AnalyticsValues.triggerRematch);
      await _drain();
      expect(sink.named(AnalyticsEvents.matchStart).map((e) => e.params['match_number']), [5, 6]);
      expect(prefs.getInt(AnalyticsService.prefsMatchCount), 6);
    });
  });
}
