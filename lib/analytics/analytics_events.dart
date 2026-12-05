/// Event / parameter names and values (GA4 limits: names <= 40 chars,
/// <= 25 params per event, string values <= 100 chars).
library;

import 'package:aru_mobile_kit/aru_mobile_kit.dart';

class AnalyticsEvents {
  AnalyticsEvents._();

  static const appOpen = AruAnalyticsEvents.appOpen;
  static const matchStart = 'match_start';
  static const roundEnd = AruAnalyticsEvents.roundEnd;
  static const matchEnd = 'match_end';
  static const matchQuit = 'match_quit';
  static const matchEndChoice = 'match_end_choice';
  static const settingsOpen = 'settings_open';
  static const howToPlayOpen = 'how_to_play_open';
  static const settingsChange = AruAnalyticsEvents.settingsChange;
}

class AnalyticsParams {
  AnalyticsParams._();

  static const deviceId = 'device_id';
  static const openCount = AruAnalyticsParams.openCount;
  static const matchNumber = 'match_number';
  static const trigger = 'trigger';
  static const winScore = 'win_score';
  static const mode = AruAnalyticsParams.mode;
  static const foulPenalty = 'foul_penalty';
  static const round = 'round';
  static const outcome = AruAnalyticsParams.outcome;
  static const winner = 'winner';
  static const p1Ms = 'p1_ms';
  static const p2Ms = 'p2_ms';
  static const foulPlayer = 'foul_player';
  static const foulReason = 'foul_reason';
  static const scoreP1 = 'score_p1';
  static const scoreP2 = 'score_p2';
  static const score = AruAnalyticsParams.score;
  static const rounds = AruAnalyticsParams.rounds;
  static const ties = 'ties';
  static const fouls = 'fouls';
  static const noContests = 'no_contests';
  static const p1BestMs = 'p1_best_ms';
  static const p1AvgMs = 'p1_avg_ms';
  static const p2BestMs = 'p2_best_ms';
  static const p2AvgMs = 'p2_avg_ms';
  static const from = 'from';
  static const choice = 'choice';
  static const source = 'source';
  static const setting = AruAnalyticsParams.setting;
  static const value = AruAnalyticsParams.value;
}

class AnalyticsUserProps {
  AnalyticsUserProps._();

  static const deviceId = 'device_id';
}

class AnalyticsValues {
  AnalyticsValues._();

  // round_end outcome
  static const win = 'win';
  static const tie = 'tie';
  static const foul = 'foul';
  static const noContest = 'no_contest';

  // players
  static const p1 = 'p1';
  static const p2 = 'p2';
  static const none = 'none';

  // match_start trigger
  static const triggerNew = 'new';
  static const triggerRematch = 'rematch';
  static const triggerRestart = 'restart';

  // match_quit from (both buttons live on the pause card)
  static const fromHome = 'home';
  static const fromRestart = 'restart';

  // match_end_choice
  static const choiceRematch = 'rematch';
  static const choiceSettings = 'settings';
  static const choiceHome = 'home';

  // sources
  static const sourceHome = AruAnalyticsValues.home;
  static const sourceSettings = AruAnalyticsValues.settings;

  // settings_change setting
  static const settingLanguage = AruAnalyticsValues.language;
  static const settingColorBlind = 'color_blind';
  static const settingReduceMotion = AruAnalyticsValues.reduceMotion;
}

class AnalyticsLimits {
  AnalyticsLimits._();

  static const maxName = AruAnalyticsLimits.maxName;
  static const maxParams = AruAnalyticsLimits.maxParams;
  static const maxStringValue = AruAnalyticsLimits.maxStringValue;
  static const maxUserPropertyValue = AruAnalyticsLimits.maxUserPropertyValue;
}
