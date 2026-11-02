/// Immutable snapshots of a duel, consumed by the UI and tests.
library;

import 'duel_settings.dart';
import 'signal_palette.dart';

enum Player {
  p1,
  p2;

  Player get other => this == Player.p1 ? Player.p2 : Player.p1;
}

enum DuelPhase {
  /// Cooldown at match start / after resume. Input locked.
  ready,

  /// Neutral orb, random delay running. Tap = foul.
  waiting,

  /// Target Color mode: orb shows a wrong color. Tap = foul.
  decoy,

  /// Orb shows the target color. First valid tap scores.
  signal,

  // Result phases hold the result on screen for resultHoldMs (input locked),
  // then go straight to a fresh neutral waiting period.
  scored,
  foul,
  noContest,
  tie,

  paused,
  matchOver,
}

enum FoulReason { early, decoy, guess }

enum RoundOutcome { scored, foul, noContest, tie }

/// Reaction time as shown on screen: whole milliseconds, truncated.
///
/// The engine compares players with this exact value, so two times that
/// read the same on screen are always a tie (248.1 vs 248.9 → both 248).
int reactionMs(Duration reaction) => reaction.inMicroseconds ~/ 1000;

/// One finished round of the match, in play order (end-screen history).
class RoundRecord {
  const RoundRecord({
    required this.number,
    required this.outcome,
    this.winner,
    this.p1Ms,
    this.p2Ms,
    this.foulBy,
    this.reason,
  });

  /// 1-based position in the match (ties and no-contests count).
  final int number;
  final RoundOutcome outcome;

  /// Player who got +1 this round (null for ties, no-contests and fouls
  /// whose penalty gives the rival nothing).
  final Player? winner;

  /// Reaction times; null = that player did not make a valid tap.
  final int? p1Ms;
  final int? p2Ms;
  final Player? foulBy;
  final FoulReason? reason;

  int? msFor(Player p) => p == Player.p1 ? p1Ms : p2Ms;

  static RoundRecord fromResult(int number, RoundResult r) {
    final p1 = r.msFor(Player.p1);
    final p2 = r.msFor(Player.p2);
    return RoundRecord(
      number: number,
      outcome: r.outcome,
      winner: r.outcome == RoundOutcome.tie ? null : r.winner,
      p1Ms: r.outcome == RoundOutcome.foul ? null : p1,
      p2Ms: r.outcome == RoundOutcome.foul ? null : p2,
      foulBy: r.foulBy,
      reason: r.reason,
    );
  }
}

class RoundResult {
  const RoundResult({
    required this.outcome,
    this.winner,
    this.foulBy,
    this.reason,
    this.winnerMs,
    this.loserMs,
  });

  final RoundOutcome outcome;
  final Player? winner;
  final Player? foulBy;
  final FoulReason? reason;

  /// For ties both players' times are in [winnerMs] (p1) / [loserMs] (p2).
  final int? winnerMs;
  final int? loserMs;

  int? msFor(Player p) {
    if (outcome == RoundOutcome.tie) {
      return p == Player.p1 ? winnerMs : loserMs;
    }
    if (winner == null) return null;
    return p == winner ? winnerMs : loserMs;
  }

  RoundResult withLoserMs(int ms) => RoundResult(
    outcome: outcome,
    winner: winner,
    foulBy: foulBy,
    reason: reason,
    winnerMs: winnerMs,
    loserMs: ms,
  );
}

class PlayerStats {
  const PlayerStats({this.reactions = const [], this.fouls = 0});

  final List<int> reactions;
  final int fouls;

  int? get bestMs => reactions.isEmpty ? null : reactions.reduce((a, b) => a < b ? a : b);

  int? get averageMs =>
      reactions.isEmpty ? null : (reactions.reduce((a, b) => a + b) / reactions.length).round();

  PlayerStats addReaction(int ms) => PlayerStats(reactions: [...reactions, ms], fouls: fouls);

  PlayerStats addFoul() => PlayerStats(reactions: reactions, fouls: fouls + 1);

  /// Undo of the latest [addReaction] (late-tap correction).
  PlayerStats withoutLastReaction() => PlayerStats(
    reactions: reactions.isEmpty ? reactions : reactions.sublist(0, reactions.length - 1),
    fouls: fouls,
  );
}

class DuelState {
  const DuelState({
    required this.phase,
    required this.settings,
    this.scores = const [0, 0],
    this.stats = const [PlayerStats(), PlayerStats()],
    this.round = 0,
    this.orbColor,
    this.orbShape,
    this.signalAt,
    this.lastResult,
    this.matchWinner,
    this.tappedThisRound = const [false, false],
    this.rounds = const [],
  });

  final DuelPhase phase;
  final DuelSettings settings;
  final List<int> scores;
  final List<PlayerStats> stats;

  /// Number of rounds started (ties and no-contests included).
  final int round;

  /// Color currently filling the orb; null = neutral ring.
  final SignalColor? orbColor;
  final SignalShape? orbShape;

  /// Engine clock time the signal was scheduled (signal phase onwards).
  final Duration? signalAt;
  final RoundResult? lastResult;
  final Player? matchWinner;

  /// Per-player lock for the current round. First pointer-down counts;
  /// later taps on that half are ignored until the next waiting period.
  final List<bool> tappedThisRound;

  /// Every finished round of this match, oldest first.
  final List<RoundRecord> rounds;

  int scoreOf(Player p) => scores[p.index];
  PlayerStats statsOf(Player p) => stats[p.index];
  bool hasTapped(Player p) => tappedThisRound[p.index];

  bool get isSignal => phase == DuelPhase.signal;
  bool get inputLocked => switch (phase) {
    DuelPhase.waiting || DuelPhase.decoy || DuelPhase.signal => false,
    _ => true,
  };

  DuelState copyWith({
    DuelPhase? phase,
    DuelSettings? settings,
    List<int>? scores,
    List<PlayerStats>? stats,
    int? round,
    SignalColor? orbColor,
    SignalShape? orbShape,
    bool clearOrb = false,
    Duration? signalAt,
    bool clearSignal = false,
    RoundResult? lastResult,
    bool clearResult = false,
    Player? matchWinner,
    bool clearWinner = false,
    List<bool>? tappedThisRound,
    bool clearTapped = false,
    List<RoundRecord>? rounds,
  }) {
    return DuelState(
      phase: phase ?? this.phase,
      settings: settings ?? this.settings,
      scores: scores ?? this.scores,
      stats: stats ?? this.stats,
      round: round ?? this.round,
      orbColor: clearOrb ? null : (orbColor ?? this.orbColor),
      orbShape: clearOrb ? null : (orbShape ?? this.orbShape),
      signalAt: clearSignal ? null : (signalAt ?? this.signalAt),
      lastResult: clearResult ? null : (lastResult ?? this.lastResult),
      matchWinner: clearWinner ? null : (matchWinner ?? this.matchWinner),
      tappedThisRound: clearTapped
          ? const [false, false]
          : (tappedThisRound ?? this.tappedThisRound),
      rounds: rounds ?? this.rounds,
    );
  }
}
