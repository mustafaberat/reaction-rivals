/// Tie banner + match-end round list captures (review shots).
///
/// Run: `flutter test tool/capture_round_results.dart`
/// Out: build/round_results/*.png
// ignore_for_file: invalid_use_of_visible_for_testing_member
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reaction_duel/app.dart';
import 'package:reaction_duel/app_scope.dart';
import 'package:reaction_duel/config/app_config.dart';
import 'package:reaction_duel/engine/clock.dart';
import 'package:reaction_duel/engine/duel_engine.dart';
import 'package:reaction_duel/engine/duel_settings.dart';
import 'package:reaction_duel/engine/duel_state.dart';
import 'package:reaction_duel/engine/rng.dart';
import 'package:reaction_duel/game/duel_screen.dart';
import 'package:reaction_duel/game/match_end_overlay.dart';
import 'package:reaction_duel/services/settings_service.dart';
import 'package:reaction_duel/services/stats_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _out = 'build/round_results';
const List<Size> _sizes = [Size(320, 568), Size(390, 844)];
const double _dpr = 3;

DuelState sampleEndState() {
  return const DuelState(
    phase: DuelPhase.matchOver,
    settings: DuelSettings(winScore: 5),
    scores: [5, 3],
    matchWinner: Player.p1,
    stats: [
      PlayerStats(reactions: [245, 231, 262, 219, 240, 228, 233], fouls: 0),
      PlayerStats(reactions: [312, 259, 244, 251, 266, 241], fouls: 1),
    ],
    rounds: [
      RoundRecord(number: 1, outcome: RoundOutcome.scored, winner: Player.p1, p1Ms: 245, p2Ms: 312),
      RoundRecord(number: 2, outcome: RoundOutcome.scored, winner: Player.p2, p1Ms: 262, p2Ms: 244),
      RoundRecord(number: 3, outcome: RoundOutcome.tie, p1Ms: 248, p2Ms: 248),
      RoundRecord(
        number: 4,
        outcome: RoundOutcome.foul,
        winner: Player.p1,
        foulBy: Player.p2,
        reason: FoulReason.early,
      ),
      RoundRecord(number: 5, outcome: RoundOutcome.scored, winner: Player.p1, p1Ms: 219, p2Ms: 251),
      RoundRecord(number: 6, outcome: RoundOutcome.noContest),
      RoundRecord(number: 7, outcome: RoundOutcome.scored, winner: Player.p2, p1Ms: 266, p2Ms: 241),
      RoundRecord(number: 8, outcome: RoundOutcome.scored, winner: Player.p2, p1Ms: 259, p2Ms: 240),
      RoundRecord(number: 9, outcome: RoundOutcome.scored, winner: Player.p1, p1Ms: 228, p2Ms: 235),
      RoundRecord(number: 10, outcome: RoundOutcome.scored, winner: Player.p1, p1Ms: 233, p2Ms: null),
    ],
  );
}

DuelEngine tieEngine() {
  final clock = FakeClock();
  final engine = DuelEngine(clock: clock, rng: SeededRng(3))..start();
  for (var i = 0; i < 8 && engine.state.phase != DuelPhase.signal; i++) {
    clock.set(engine.nextDeadline!);
    engine.tick();
  }
  final s = engine.state.signalAt!;
  engine.tap(Player.p1, at: s + const Duration(microseconds: 248100));
  engine.tap(Player.p2, at: s + const Duration(microseconds: 248900));
  return engine;
}

void main() {
  for (final lang in ['tr', 'en']) {
    for (final size in _sizes) {
      final tag = '${lang}_${size.width.toInt()}x${size.height.toInt()}';
      testWidgets('tie banner $tag', (tester) async {
        await tester.runAsync(_loadFonts);
        final services = await _services(lang);
        await _shot(
          tester,
          size,
          services,
          DuelScreen(
            config: const MatchConfig(p1Name: 'Deniz', p2Name: 'Mert'),
            engine: tieEngine(),
            driveTimers: false,
            showCoach: false,
          ),
          '$_out/tie_banner_$tag.png',
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('match end rounds $tag', (tester) async {
        await tester.runAsync(_loadFonts);
        final services = await _services(lang);
        await _shot(
          tester,
          size,
          services,
          MatchEndOverlay(
            state: sampleEndState(),
            names: const ['Deniz', 'Mert'],
            series: const [2, 1],
            onRematch: () {},
            onChangeSettings: () {},
            onHome: () {},
          ),
          '$_out/match_end_$tag.png',
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}

Future<AppServices> _services(String lang) async {
  SharedPreferences.setMockInitialValues({
    PrefsKeys.language: lang,
    PrefsKeys.onboardingDone: true,
  });
  final prefs = await SharedPreferences.getInstance();
  return AppServices(settings: SettingsService(prefs), stats: StatsService(prefs));
}

Future<void> _shot(
  WidgetTester tester,
  Size size,
  AppServices services,
  Widget home,
  String path,
) async {
  tester.view.physicalSize = size * _dpr;
  tester.view.devicePixelRatio = _dpr;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: ReactionDuelApp(services: services, home: home),
    ),
  );
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
  final bytes = await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: _dpr);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  final file = File(path);
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(bytes!);
}

Future<void> _loadFonts() async {
  Future<ByteData> bytes(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());

  final root = Platform.environment['FLUTTER_ROOT'];
  final icons = FontLoader('MaterialIcons')
    ..addFont(bytes('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'));
  await icons.load();

  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(bytes('assets/fonts/$f'));
    }
    await loader.load();
  }

  await family('Baloo2', ['Baloo2-Bold.ttf', 'Baloo2-ExtraBold.ttf']);
  await family('Nunito', ['Nunito-Regular.ttf', 'Nunito-SemiBold.ttf', 'Nunito-Bold.ttf']);
  await family('ZenMaruGothic', ['ZenMaruGothic-Bold.ttf']);
  await family('Jua', ['Jua-Regular.ttf']);
  await family('ZCOOLKuaiLe', ['ZCOOLKuaiLe-Regular.ttf']);
}
