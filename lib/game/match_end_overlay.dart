/// Match end: one upright card over the whole board.
///
/// Winner + loser dinos, title, stats, Rematch, then Change settings / Home.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../components/app_button.dart';
import '../config/tokens.dart';
import '../engine/duel_settings.dart';
import '../engine/duel_state.dart';
import '../l10n/app_localizations.dart';
import '../theme/celebration.dart';
import '../theme/dino_art.dart';
import '../theme/decor.dart';

class MatchEndOverlay extends StatelessWidget {
  const MatchEndOverlay({
    required this.state,
    required this.names,
    required this.series,
    required this.onRematch,
    required this.onChangeSettings,
    required this.onHome,
    this.newRecord = false,
    this.reduceMotion = false,
    super.key,
  });

  final DuelState state;
  final List<String> names;
  final List<int> series;
  final bool newRecord;
  final bool reduceMotion;
  final VoidCallback onRematch;
  final VoidCallback onChangeSettings;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
      duration: AppMotion.medium,
      builder: (context, t, child) => Opacity(opacity: t, child: child),
      child: ColoredBox(
        color: AppColors.scrim,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ThemeDecor(kind: DecorKind.overlay),
            LayoutBuilder(
              builder: (context, constraints) {
                return _EndCard(
                  overlay: this,
                  constraints: constraints,
                  padding: padding,
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _EndCard extends StatelessWidget {
  const _EndCard({
    required this.overlay,
    required this.constraints,
    required this.padding,
  });

  final MatchEndOverlay overlay;
  final BoxConstraints constraints;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context).textTheme;
    final s = overlay.state;
    final winner = s.matchWinner ?? Player.p1;
    final loser = winner.other;
    final winnerInk = dinoAccent(winner);

    final short = AppLayout.short(constraints.maxHeight);
    final tiny = AppLayout.tiny(constraints.maxHeight);
    final padH = tiny ? AppDimens.pageTight : AppDimens.page;
    final cardPad = tiny ? AppDimens.gapM : AppDimens.gapL;
    final rematchH = tiny
        ? AppDimens.buttonHeightSmall
        : AppDimens.buttonHeight;

    final innerW = math.min(
      constraints.maxWidth - padH * 2,
      AppDimens.endCardMaxWidth,
    );
    final heightSize = AppLayout.endWinSize(constraints.maxHeight);
    final widthSize = ((innerW - cardPad * 2 - AppDimens.gapL) / 2.2).clamp(
      72.0,
      120.0,
    );
    final winSize = math.min(heightSize, widthSize);
    final loseSize = AppLayout.endLoseSize(winSize);
    final nameSize = tiny ? 20.0 : AppType.endName;
    final scoreSize = tiny ? 30.0 : AppType.endScore;
    final bodySize = tiny ? 14.0 : AppType.bodySmall;
    final dinoGap = tiny ? AppDimens.gapM : AppDimens.gapL;

    Widget dino(
      Player player, {
      required CharacterMood mood,
      required double size,
      required bool flip,
      bool crowned = false,
    }) {
      return DinoArt.forPlayer(
        player,
        mood: mood,
        size: size,
        flip: flip,
        crowned: crowned,
      );
    }

    Widget dinos() => SizedBox(
      height: DinoArt.heightFor(winSize) + winSize * 0.18,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          const Positioned.fill(child: ConfettiBurst()),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Padding(
                padding: EdgeInsets.only(top: winSize * 0.1),
                child: dino(
                  winner,
                  mood: CharacterMood.happy,
                  size: winSize,
                  flip: false,
                  crowned: true,
                ),
              ),
              SizedBox(width: dinoGap),
              Padding(
                padding: EdgeInsets.only(top: winSize * 0.16),
                child: dino(
                  loser,
                  mood: CharacterMood.nextTime,
                  size: loseSize,
                  flip: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    Widget title() => Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          key: const ValueKey('match-end-winner-dot'),
          width: AppDimens.dot,
          height: AppDimens.dot,
          decoration: BoxDecoration(color: winnerInk, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppDimens.gapS),
        Flexible(
          child: Text(
            l10n.endWinner(overlay.names[winner.index]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.displayMedium!.copyWith(
              fontSize: nameSize,
              color: winnerInk,
            ),
          ),
        ),
      ],
    );

    Widget score() => Text(
      '${s.scoreOf(winner)}${AppGlyphs.scoreDash}${s.scoreOf(loser)}',
      style: theme.displayLarge!.copyWith(
        fontSize: scoreSize,
        fontFeatures: AppFonts.tabular,
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        padH,
        math.max(padding.top, AppDimens.gapS) + AppDimens.gapS,
        padH,
        math.max(padding.bottom, AppDimens.gapS) + AppDimens.gapS,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AppDimens.endCardMaxWidth,
            maxHeight: constraints.maxHeight,
          ),
          child: SingleChildScrollView(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppDimens.cardRadius),
                border: Border.all(
                  color: AppColors.outline,
                  width: AppDimens.cardOutline,
                ),
                boxShadow: AppShadows.card,
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  cardPad,
                  short ? AppDimens.gapM : AppDimens.gapL,
                  cardPad,
                  cardPad,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    dinos(),
                    SizedBox(height: tiny ? AppDimens.gapS : AppDimens.gapM),
                    title(),
                    const SizedBox(height: AppDimens.gapXs),
                    score(),
                    Text(
                      l10n.winRule(s.settings.winScore),
                      key: const ValueKey('match-end-win-rule'),
                      textAlign: TextAlign.center,
                      style: theme.bodySmall!.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                    if (overlay.newRecord) ...[
                      const SizedBox(height: AppDimens.gapS),
                      _Badge(text: l10n.endNewRecord),
                    ],
                    SizedBox(height: tiny ? AppDimens.gapS : AppDimens.gapM),
                    _RoundsTable(
                      overlay: overlay,
                      bodySize: bodySize,
                      compact: tiny,
                      listMaxHeight: tiny
                          ? 82
                          : short
                          ? 124
                          : 172,
                    ),
                    SizedBox(height: tiny ? AppDimens.gapM : AppDimens.gapL),
                    AppButton(
                      label: l10n.endRematch,
                      icon: Icons.replay_rounded,
                      height: rematchH,
                      onPressed: overlay.onRematch,
                    ),
                    const SizedBox(height: AppDimens.gapS),
                    _EndSecondaryActions(
                      changeLabel: l10n.endChangeSettings,
                      homeLabel: l10n.home,
                      onChangeSettings: overlay.onChangeSettings,
                      onHome: overlay.onHome,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EndSecondaryActions extends StatelessWidget {
  const _EndSecondaryActions({
    required this.changeLabel,
    required this.homeLabel,
    required this.onChangeSettings,
    required this.onHome,
  });

  final String changeLabel;
  final String homeLabel;
  final VoidCallback onChangeSettings;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    AppButton outlined(String label, IconData icon, VoidCallback onPressed) {
      return AppButton.secondary(
        label: label,
        icon: icon,
        expand: true,
        compact: true,
        height: AppDimens.buttonHeightSmall,
        onPressed: onPressed,
      );
    }

    return Row(
      children: [
        Expanded(
          child: outlined(
            changeLabel,
            Icons.tune_rounded,
            onChangeSettings,
          ),
        ),
        const SizedBox(width: AppDimens.gapS),
        Expanded(child: outlined(homeLabel, Icons.home_outlined, onHome)),
      ],
    );
  }
}

/// Round-by-round history (both times per round, who got the point) with
/// best / average / series underneath. Columns line up with the player
/// names; the round list scrolls on its own so the buttons stay in view.
class _RoundsTable extends StatefulWidget {
  const _RoundsTable({
    required this.overlay,
    required this.bodySize,
    required this.listMaxHeight,
    required this.compact,
  });

  final MatchEndOverlay overlay;
  final double bodySize;
  final double listMaxHeight;

  /// Tiny screens: footer keeps Best + Series only.
  final bool compact;

  @override
  State<_RoundsTable> createState() => _RoundsTableState();
}

class _RoundsTableState extends State<_RoundsTable> {
  final ScrollController _scroll = ScrollController();

  static const int _flexLead = 12;

  /// Room for the list scrollbar; header and footer keep it too so the
  /// columns stay aligned.
  static const double _scrollGutter = 10;
  static const int _flexMs = 10;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context).textTheme;
    final overlay = widget.overlay;
    final s = overlay.state;
    final names = overlay.names;
    String ms(int? v) => v == null ? l10n.duelNoTime : l10n.duelMs(v);

    final base = theme.titleMedium!.copyWith(
      fontSize: widget.bodySize,
      height: 1.25,
      fontFeatures: AppFonts.tabular,
    );
    final muted = base.copyWith(color: AppColors.textMuted);
    final head = theme.bodySmall!.copyWith(fontSize: widget.bodySize, height: 1.25);

    Widget cell(InlineSpan span, {TextAlign align = TextAlign.right, TextStyle? style}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Text.rich(
            span,
            textAlign: align,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style ?? base,
          ),
        );

    Widget line(Widget lead, Widget a, Widget b, {Key? key, Color? tint}) {
      final row = Padding(
        key: key,
        padding: const EdgeInsets.only(right: _scrollGutter),
        child: Row(
          children: [
            Expanded(flex: _flexLead, child: lead),
            Expanded(flex: _flexMs, child: a),
            Expanded(flex: _flexMs, child: b),
          ],
        ),
      );
      if (tint == null) return row;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: tint,
          borderRadius: BorderRadius.circular(AppDimens.gapXs),
        ),
        child: row,
      );
    }

    String foulLabel(FoulReason r) => switch (r) {
      FoulReason.early => l10n.endFoulEarly,
      FoulReason.decoy => l10n.endFoulDecoy,
      FoulReason.guess => l10n.endFoulGuess,
    };

    InlineSpan outcome(RoundRecord r) {
      TextSpan who(Player p, String suffix) => TextSpan(
        text: '${names[p.index]}$suffix',
        style: base.copyWith(color: dinoAccent(p), fontWeight: FontWeight.w800),
      );
      switch (r.outcome) {
        case RoundOutcome.scored:
          return who(r.winner!, ' +1');
        case RoundOutcome.tie:
          return TextSpan(text: l10n.duelTie, style: muted.copyWith(fontWeight: FontWeight.w800));
        case RoundOutcome.noContest:
          return TextSpan(text: l10n.endNoTap, style: muted);
        case RoundOutcome.foul:
          if (r.winner != null) return who(r.winner!, ' +1');
          if (s.settings.penalty == FoulPenalty.selfMinusOne) {
            return who(r.foulBy!, ' ${l10n.duelMinusOne}');
          }
          return TextSpan(text: l10n.duelNoTime, style: muted);
      }
    }

    Widget msCell(RoundRecord r, Player p) {
      if (r.outcome == RoundOutcome.foul && r.foulBy == p) {
        return cell(
          TextSpan(
            children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Icon(
                  Icons.close_rounded,
                  size: widget.bodySize,
                  color: AppColors.danger,
                ),
              ),
              TextSpan(text: foulLabel(r.reason!)),
            ],
          ),
          style: base.copyWith(color: AppColors.danger, fontWeight: FontWeight.w800),
        );
      }
      final won = r.winner == p && r.outcome == RoundOutcome.scored;
      return cell(
        TextSpan(text: ms(r.msFor(p))),
        style: won ? base.copyWith(color: dinoAccent(p), fontWeight: FontWeight.w800) : base,
      );
    }

    Widget roundRow(RoundRecord r) => line(
      key: ValueKey('end-round-${r.number}'),
      tint: r.outcome == RoundOutcome.tie ? AppColors.surfaceHigh.withValues(alpha: 0.55) : null,
      cell(
        TextSpan(
          children: [
            TextSpan(text: '${r.number}  ', style: muted),
            outcome(r),
          ],
        ),
        align: TextAlign.left,
      ),
      msCell(r, Player.p1),
      msCell(r, Player.p2),
    );

    Widget footer(String label, String a, String b) => line(
      cell(TextSpan(text: label), align: TextAlign.left, style: muted),
      cell(TextSpan(text: a)),
      cell(TextSpan(text: b)),
    );

    final p1 = s.statsOf(Player.p1);
    final p2 = s.statsOf(Player.p2);
    final rounds = s.rounds;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.highlight,
        borderRadius: BorderRadius.circular(AppDimens.chipRadius),
        border: Border.all(color: AppColors.stroke, width: AppDimens.hairline),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.gapM, vertical: AppDimens.gapS),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            line(
              cell(TextSpan(text: l10n.endRounds), align: TextAlign.left, style: head),
              cell(
                TextSpan(text: names[0]),
                style: head.copyWith(color: dinoAccent(Player.p1), fontWeight: FontWeight.w700),
              ),
              cell(
                TextSpan(text: names[1]),
                style: head.copyWith(color: dinoAccent(Player.p2), fontWeight: FontWeight.w700),
              ),
            ),
            const Divider(height: AppDimens.gapXs, thickness: 1, color: AppColors.hairline),
            if (rounds.isNotEmpty)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: widget.listMaxHeight),
                child: Scrollbar(
                  controller: _scroll,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    key: const ValueKey('end-rounds-list'),
                    controller: _scroll,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [for (final r in rounds) roundRow(r)],
                    ),
                  ),
                ),
              ),
            const Divider(height: AppDimens.gapS, thickness: 1, color: AppColors.hairline),
            footer(l10n.endBest, ms(p1.bestMs), ms(p2.bestMs)),
            if (!widget.compact) footer(l10n.endAverage, ms(p1.averageMs), ms(p2.averageMs)),
            footer(l10n.endSeries, '${overlay.series[0]}', '${overlay.series[1]}'),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.gapM,
        vertical: AppDimens.gapXs,
      ),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppDimens.chipRadius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.bolt_rounded,
            size: AppDimens.iconSmall,
            color: AppColors.accent,
          ),
          const SizedBox(width: AppDimens.gapXs),
          Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall!.copyWith(color: AppColors.accent),
          ),
        ],
      ),
    );
  }
}
