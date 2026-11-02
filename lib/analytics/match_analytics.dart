/// Turns duel state changes into match / round events for one DuelScreen.
///
/// A round is reported once, after it can no longer change:
/// * the next round's waiting period started, or the duel paused (a pause
///   cancels the round, so no late tap can correct it), or
/// * the match-end card actually showed (deciding round), or the match was
///   quit.
/// Until then a rival tap delivered late (loser ms, or the rare late-tap
/// correction) may still rewrite the latest round, so nothing is sent early.
/// [onState] only compares a few ints; the send itself runs off the caller's
/// stack via [AnalyticsService.logEvent].
library;

import '../engine/duel_settings.dart';
import '../engine/duel_state.dart';
import 'analytics_events.dart';
import 'analytics_service.dart';

class MatchAnalytics {
  MatchAnalytics([this._service]);

  final AnalyticsService? _service;
  AnalyticsService get _a => _service ?? AnalyticsService.instance;

  int _matchNumber = 0;
  DuelSettings? _settings;
  bool _active = false;
  bool _ended = false;
  int _sentRounds = 0;
  final Map<int, (int, int)> _scoresAfter = {};

  int get matchNumber => _matchNumber;

  /// New match (first start, rematch, or restart from the pause card).
  void matchStarted(DuelSettings settings, {required String trigger}) {
    _matchNumber = _a.nextMatchNumber();
    _settings = settings;
    _active = true;
    _ended = false;
    _sentRounds = 0;
    _scoresAfter.clear();
    _a.logEvent(AnalyticsEvents.matchStart, {
      AnalyticsParams.matchNumber: _matchNumber,
      AnalyticsParams.trigger: trigger,
      AnalyticsParams.winScore: settings.winScore,
      AnalyticsParams.mode: settings.mode.name,
      AnalyticsParams.foulPenalty: settings.penalty.name,
    });
  }

  /// Engine listener hook. Cheap; safe on the tap path.
  void onState(DuelState s) {
    if (!_active || _ended) return;
    final n = s.rounds.length;
    if (n == 0) return;
    final int settled;
    switch (s.phase) {
      case DuelPhase.scored:
      case DuelPhase.foul:
      case DuelPhase.noContest:
      case DuelPhase.tie:
      case DuelPhase.matchOver:
        _scoresAfter[s.rounds.last.number] = (s.scores[0], s.scores[1]);
        settled = n - 1;
      case DuelPhase.ready:
      case DuelPhase.waiting:
      case DuelPhase.decoy:
      case DuelPhase.signal:
      case DuelPhase.paused:
        settled = n;
    }
    if (settled > _sentRounds) _flush(s, settled);
  }

  /// End card is on screen: settle the deciding round, then match_end once.
  void matchEnded(DuelState s) {
    if (!_active || _ended || s.phase != DuelPhase.matchOver) return;
    _flush(s, s.rounds.length);
    _ended = true;
    _active = false;
    final winner = s.matchWinner;
    var ties = 0, fouls = 0, noContests = 0;
    for (final r in s.rounds) {
      switch (r.outcome) {
        case RoundOutcome.tie:
          ties++;
        case RoundOutcome.foul:
          fouls++;
        case RoundOutcome.noContest:
          noContests++;
        case RoundOutcome.scored:
          break;
      }
    }
    final p1 = s.statsOf(Player.p1);
    final p2 = s.statsOf(Player.p2);
    final settings = _settings ?? s.settings;
    _a.logEvent(AnalyticsEvents.matchEnd, {
      AnalyticsParams.matchNumber: _matchNumber,
      AnalyticsParams.winner: winner == null ? AnalyticsValues.none : _player(winner),
      AnalyticsParams.score: '${s.scores[0]}-${s.scores[1]}',
      AnalyticsParams.scoreP1: s.scores[0],
      AnalyticsParams.scoreP2: s.scores[1],
      AnalyticsParams.rounds: s.rounds.length,
      AnalyticsParams.ties: ties,
      AnalyticsParams.fouls: fouls,
      AnalyticsParams.noContests: noContests,
      AnalyticsParams.p1BestMs: p1.bestMs,
      AnalyticsParams.p1AvgMs: p1.averageMs,
      AnalyticsParams.p2BestMs: p2.bestMs,
      AnalyticsParams.p2AvgMs: p2.averageMs,
      AnalyticsParams.winScore: settings.winScore,
      AnalyticsParams.mode: settings.mode.name,
    });
  }

  /// Left a running match from the pause card (home or restart).
  void matchQuit(DuelState s, {required String from}) {
    if (!_active || _ended) return;
    _flush(s, s.rounds.length);
    _active = false;
    _a.logEvent(AnalyticsEvents.matchQuit, {
      AnalyticsParams.matchNumber: _matchNumber,
      AnalyticsParams.round: s.rounds.length,
      AnalyticsParams.score: '${s.scores[0]}-${s.scores[1]}',
      AnalyticsParams.scoreP1: s.scores[0],
      AnalyticsParams.scoreP2: s.scores[1],
      AnalyticsParams.from: from,
    });
  }

  /// Button picked on the match-end card.
  void endChoice(String choice) {
    _a.logEvent(AnalyticsEvents.matchEndChoice, {
      AnalyticsParams.matchNumber: _matchNumber,
      AnalyticsParams.choice: choice,
    });
  }

  bool get isRunning => _active && !_ended;

  void _flush(DuelState s, int upTo) {
    final limit = upTo > s.rounds.length ? s.rounds.length : upTo;
    for (var i = _sentRounds; i < limit; i++) {
      _sendRound(s.rounds[i], s);
    }
    if (limit > _sentRounds) _sentRounds = limit;
  }

  void _sendRound(RoundRecord r, DuelState s) {
    final (sp1, sp2) = _scoresAfter[r.number] ?? (s.scores[0], s.scores[1]);
    final foulBy = r.foulBy;
    final reason = r.reason;
    final winner = r.winner;
    _a.logEvent(AnalyticsEvents.roundEnd, {
      AnalyticsParams.matchNumber: _matchNumber,
      AnalyticsParams.round: r.number,
      AnalyticsParams.outcome: outcomeName(r.outcome),
      AnalyticsParams.winner: winner == null ? AnalyticsValues.none : _player(winner),
      AnalyticsParams.p1Ms: r.p1Ms,
      AnalyticsParams.p2Ms: r.p2Ms,
      AnalyticsParams.foulPlayer: foulBy == null ? null : _player(foulBy),
      AnalyticsParams.foulReason: reason?.name,
      AnalyticsParams.scoreP1: sp1,
      AnalyticsParams.scoreP2: sp2,
    });
  }

  static String outcomeName(RoundOutcome o) => switch (o) {
    RoundOutcome.scored => AnalyticsValues.win,
    RoundOutcome.tie => AnalyticsValues.tie,
    RoundOutcome.foul => AnalyticsValues.foul,
    RoundOutcome.noContest => AnalyticsValues.noContest,
  };

  static String _player(Player p) => p == Player.p1 ? AnalyticsValues.p1 : AnalyticsValues.p2;
}
