import 'package:dartchess/dartchess.dart';
import 'package:lichess_mobile/src/model/common/eval.dart';

/// The chance, in percent (0 to 100), that [side] wins, given the score of an engine [line].
///
/// This is the logistic curve Lichess uses for winning chances (see [PvData.winningChances]),
/// rescaled from -1..1 to 0..100: 0 cp is 50 %, +1 pawn is about 59 % and +3 pawns about 75 %.
///
/// The curve flattens out, so the same loss of centipawns costs less in a position that is already
/// won or lost. Scores beyond +-10 pawns are clamped, and a mate scores higher the nearer it is
/// (a mate in 1 is about 99.9 %, a mate in 10 or more about 98.3 %).
///
/// A line without a score is 50 %.
double winPercent(PvData line, Side side) => (line.winningChances(side) + 1) * 50;
