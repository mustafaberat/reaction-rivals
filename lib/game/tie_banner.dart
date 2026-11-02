/// Full-screen "TIE! – Replay the round" shown while a tie result is held.
///
/// Two copies, one per seat: the top copy is rotated 180° for the player on
/// the far side (same as the per-half texts). Each copy lists the reader's
/// own dino first with both on-screen times, then the replay round starts on
/// its own when the engine's result hold ends.
library;

import 'package:flutter/material.dart';

import '../config/tokens.dart';
import '../engine/duel_state.dart';
import '../l10n/app_localizations.dart';
import '../theme/dino_art.dart';

class TieBanner extends StatelessWidget {
  const TieBanner({
    required this.result,
    required this.names,
    this.reduceMotion = false,
    super.key,
  });

  final RoundResult result;

  /// Indexed by [Player.index].
  final List<String> names;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
        duration: AppMotion.medium,
        builder: (context, t, child) => Opacity(opacity: t, child: child),
        child: ColoredBox(
          key: const ValueKey('tie-banner'),
          color: AppColors.scrim,
          child: Column(
            children: [
              Expanded(
                child: RotatedBox(
                  quarterTurns: 2,
                  child: ExcludeSemantics(child: _seat(Player.p2)),
                ),
              ),
              const Divider(
                height: AppDimens.hairline,
                thickness: AppDimens.hairline,
                color: AppColors.hairline,
              ),
              Expanded(child: _seat(Player.p1)),
            ],
          ),
        ),
      ),
    );
  }

  /// Bottom padding (in the reader's own frame) keeps the card clear of
  /// the pause button in the corner.
  Widget _seat(Player reader) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppDimens.gapL,
      AppDimens.gapL,
      AppDimens.gapL,
      AppDimens.pauseButton + AppDimens.gapM,
    ),
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: _Pop(
          reduceMotion: reduceMotion,
          child: _TieCard(result: result, names: names, reader: reader),
        ),
      ),
    ),
  );
}

class _Pop extends StatelessWidget {
  const _Pop({required this.reduceMotion, required this.child});

  final bool reduceMotion;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.6, end: 1),
      duration: const Duration(milliseconds: 520),
      curve: Curves.elasticOut,
      builder: (context, s, child) => Transform.scale(scale: s, child: child),
      child: child,
    );
  }
}

class _TieCard extends StatelessWidget {
  const _TieCard({
    required this.result,
    required this.names,
    required this.reader,
  });

  final RoundResult result;
  final List<String> names;
  final Player reader;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context).textTheme;

    Widget player(Player p) {
      final ms = result.msFor(p);
      final ink = dinoAccent(p);
      return SizedBox(
        width: 104,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DinoArt.forPlayer(
              p,
              mood: CharacterMood.surprised,
              size: 52,
              flip: p != reader,
            ),
            const SizedBox(height: AppDimens.gapXs),
            Text(
              names[p.index],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.bodySmall!.copyWith(
                color: ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                ms == null ? l10n.duelNoTime : l10n.duelMs(ms),
                style: theme.displayMedium!.copyWith(
                  fontSize: 26,
                  height: 1.1,
                  color: ink,
                  fontFeatures: AppFonts.tabular,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: 280,
      padding: const EdgeInsets.fromLTRB(
        AppDimens.gapL,
        AppDimens.gapM,
        AppDimens.gapL,
        AppDimens.gapM,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.outline, width: 3.5),
        boxShadow: AppShadows.button,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.displaySkyFill,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.outline, width: 3),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                l10n.tieBannerTitle,
                maxLines: 1,
                style: theme.displayLarge!.copyWith(
                  fontWeight: FontWeight.w800,
                  fontSize: 40,
                  height: AppType.heroHeight,
                  color: AppColors.outline,
                  shadows: const [],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppDimens.gapS),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.replay_rounded, size: 22, color: AppColors.text),
              const SizedBox(width: AppDimens.gapXs),
              Flexible(
                child: Text(
                  l10n.duelTieSub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.titleMedium!.copyWith(
                    fontSize: AppType.resultSub,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimens.gapS),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              player(reader),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '=',
                  style: theme.displayMedium!.copyWith(
                    fontSize: 26,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              player(reader.other),
            ],
          ),
        ],
      ),
    );
  }
}
