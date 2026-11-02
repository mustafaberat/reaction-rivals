import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reaction_duel/app.dart';
import 'package:reaction_duel/app_scope.dart';
import 'package:reaction_duel/config/app_config.dart';
import 'package:reaction_duel/config/tokens.dart';
import 'package:reaction_duel/engine/duel_settings.dart';
import 'package:reaction_duel/engine/duel_state.dart';
import 'package:reaction_duel/game/match_end_overlay.dart';
import 'package:reaction_duel/services/settings_service.dart';
import 'package:reaction_duel/services/stats_service.dart';
import 'package:reaction_duel/theme/dino_art.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppServices> _services() async {
  SharedPreferences.setMockInitialValues({PrefsKeys.language: 'tr'});
  final prefs = await SharedPreferences.getInstance();
  return AppServices(settings: SettingsService(prefs), stats: StatsService(prefs));
}

DuelState _endState({Player winner = Player.p1}) {
  final p1Wins = winner == Player.p1;
  return DuelState(
    phase: DuelPhase.matchOver,
    settings: const DuelSettings(),
    scores: p1Wins ? const [3, 1] : const [1, 3],
    stats: const [
      PlayerStats(reactions: [219, 204]),
      PlayerStats(reactions: [251], fouls: 1),
    ],
    matchWinner: winner,
  );
}

void main() {
  testWidgets('rematch, change settings and home exist once and fire', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(750, 1334);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    var rematch = 0;
    var settings = 0;
    var home = 0;
    await tester.pumpWidget(
      ReactionDuelApp(
        services: await _services(),
        home: MatchEndOverlay(
          state: _endState(),
          names: const ['Deniz', 'Mert'],
          onRematch: () => rematch++,
          onChangeSettings: () => settings++,
          onHome: () => home++,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Rövanş'), findsOneWidget);
    expect(find.text('Ayarları değiştir'), findsOneWidget);
    expect(find.text('Ana sayfa'), findsOneWidget);
    expect(find.text('Deniz kazandı'), findsOneWidget);

    await tester.tap(find.text('Rövanş'));
    await tester.pump();
    expect(rematch, 1);
    expect(settings, 0);
    expect(home, 0);

    await tester.tap(find.text('Ayarları değiştir'));
    await tester.pump();
    expect(settings, 1);

    await tester.tap(find.text('Ana sayfa'));
    await tester.pump();
    expect(home, 1);
  });

  testWidgets('winner dot uses that player\'s dino accent', (tester) async {
    tester.view.physicalSize = const Size(750, 1334);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    Future<void> pumpWinner(Player winner) async {
      await tester.pumpWidget(
        ReactionDuelApp(
          services: await _services(),
          home: MatchEndOverlay(
            state: _endState(winner: winner),
            names: const ['Deniz', 'Mert'],
            onRematch: () {},
            onChangeSettings: () {},
            onHome: () {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    Color dotColor() {
      final box = tester.widget<Container>(
        find.byKey(const ValueKey('match-end-winner-dot')),
      );
      return (box.decoration! as BoxDecoration).color!;
    }

    await pumpWinner(Player.p1);
    expect(dotColor(), AppColors.trexInk);
    expect(dotColor(), isNot(PlayerHue.blue.ink));

    await pumpWinner(Player.p2);
    expect(dotColor(), AppColors.triInk);
    expect(dotColor(), isNot(PlayerHue.yellow.ink));
  });

  testWidgets('match end shows new dino painters with crown on winner', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(750, 1334);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    Future<void> pumpWinner(Player winner) async {
      await tester.pumpWidget(
        ReactionDuelApp(
          services: await _services(),
          home: MatchEndOverlay(
            state: _endState(winner: winner),
            names: const ['Deniz', 'Mert'],
            onRematch: () {},
            onChangeSettings: () {},
            onHome: () {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    Future<void> expectArt(Player winner) async {
      await pumpWinner(winner);
      expect(find.byType(DinoArt), findsNWidgets(2));
      final paints = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<DinoPainter>()
          .toList();
      expect(paints, hasLength(2));
      final crown = paints.singleWhere((p) => p.crowned);
      expect(crown.mood, CharacterMood.happy);
      expect(
        crown.kind,
        winner == Player.p1 ? DinoKind.trex : DinoKind.tri,
      );
      final loser = paints.singleWhere((p) => !p.crowned);
      expect(loser.mood, CharacterMood.nextTime);
      expect(
        loser.kind,
        winner == Player.p1 ? DinoKind.tri : DinoKind.trex,
      );
    }

    await expectArt(Player.p1);
    await expectArt(Player.p2);
  });

  testWidgets('round list: 10 rounds at 320x568 fit, scroll, buttons stay usable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320 * 3, 568 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final rounds = <RoundRecord>[
      const RoundRecord(number: 1, outcome: RoundOutcome.scored, winner: Player.p1, p1Ms: 245, p2Ms: 312),
      const RoundRecord(number: 2, outcome: RoundOutcome.tie, p1Ms: 248, p2Ms: 248),
      const RoundRecord(
        number: 3,
        outcome: RoundOutcome.foul,
        winner: Player.p2,
        foulBy: Player.p1,
        reason: FoulReason.early,
      ),
      const RoundRecord(number: 4, outcome: RoundOutcome.noContest),
      for (var i = 5; i <= 10; i++)
        RoundRecord(number: i, outcome: RoundOutcome.scored, winner: Player.p1, p1Ms: 200 + i, p2Ms: 300),
    ];
    var rematch = 0;
    await tester.pumpWidget(
      ReactionDuelApp(
        services: await _services(),
        home: MatchEndOverlay(
          state: DuelState(
            phase: DuelPhase.matchOver,
            settings: const DuelSettings(winScore: 5),
            scores: const [5, 2],
            matchWinner: Player.p1,
            rounds: rounds,
          ),
          names: const ['Deniz', 'Mert'],
          onRematch: () => rematch++,
          onChangeSettings: () {},
          onHome: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);

    expect(find.text('İlk 5 puana ulaşan kazanır'), findsOneWidget);
    expect(find.byKey(const ValueKey('end-round-1')), findsOneWidget);
    expect(find.textContaining('Berabere', findRichText: true), findsOneWidget);
    expect(find.textContaining('Erken', findRichText: true), findsOneWidget);

    // Footer: Best + Average (no Series), fully on screen at 320x568.
    expect(find.text('En iyi'), findsOneWidget);
    expect(find.text('Ortalama'), findsOneWidget);
    expect(find.text('Seri'), findsNothing);
    expect(tester.getRect(find.text('Ortalama')).bottom,
        lessThan(tester.getRect(find.text('Rövanş')).top));

    // The list scrolls on its own to the last round.
    final list = find.byKey(const ValueKey('end-rounds-list'));
    expect(list, findsOneWidget);
    await tester.drag(list, const Offset(0, -600));
    await tester.pump();
    expect(find.byKey(const ValueKey('end-round-10')), findsOneWidget);
    expect(tester.getRect(find.byKey(const ValueKey('end-round-10'))).bottom,
        lessThanOrEqualTo(tester.getRect(list).bottom + 0.5));

    final rematchRect = tester.getRect(find.text('Rövanş'));
    expect(rematchRect.bottom, lessThanOrEqualTo(568));
    await tester.tap(find.text('Rövanş'));
    await tester.pump();
    expect(rematch, 1);
  });
}
