import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:lichess_mobile/src/model/analysis/win_percent.dart';
import 'package:lichess_mobile/src/model/common/chess.dart';
import 'package:lichess_mobile/src/model/common/eval.dart';
import 'package:meta/meta.dart';

// All thresholds below are in win percent points (see [winPercent]), measured from the point of
// view of the side that moved.

/// A move that loses less than this is excellent (exclusive upper bound).
const double kExcellentMaxLoss = 2.0;

/// A move that loses less than this is good (exclusive upper bound).
const double kGoodMaxLoss = 5.0;

/// A move that loses less than this is an inaccuracy (exclusive upper bound).
const double kInaccuracyMaxLoss = 10.0;

/// A move that loses less than this is a mistake, a move that loses more is a blunder (exclusive
/// upper bound).
const double kMistakeMaxLoss = 20.0;

/// The least the best move has to be ahead of the second best one for the best move to be great.
const double kGreatMinGap = 15.0;

/// A great move has to leave the player at least this well off: there has to be something to save
/// or to turn.
const double kGreatMinWinPercent = 30.0;

/// The least a sacrifice has to be ahead of the best alternative to be brilliant.
const double kBrilliantMinGap = 5.0;

/// A brilliant move must not leave the player in a position that is already lost.
const double kBrilliantMinWinPercent = 25.0;

/// A chance only counts as missed if the player was at least this well off before the move.
const double kMissMinWinPercentBefore = 60.0;

/// How a move is judged.
enum MoveClassification {
  /// A move of the opening book.
  book,

  /// A sacrifice that holds or improves the position and is clearly better than the alternatives.
  brilliant,

  /// The only move that saves or turns the game.
  great,

  /// The first choice of the engine.
  best,

  /// Loses less than [kExcellentMaxLoss] win percent.
  excellent,

  /// Loses [kExcellentMaxLoss] to [kGoodMaxLoss] win percent.
  good,

  /// Loses [kGoodMaxLoss] to [kInaccuracyMaxLoss] win percent.
  inaccuracy,

  /// Loses [kInaccuracyMaxLoss] to [kMistakeMaxLoss] win percent.
  mistake,

  /// Loses [kMistakeMaxLoss] win percent or more, or throws away a forced mate.
  blunder,

  /// Fails to take advantage of the opponent's mistake or blunder.
  miss;

  /// Whether the move cost the player something.
  bool get isError => this == inaccuracy || this == mistake || this == blunder || this == miss;
}

/// What the classifier needs to know about a move.
@immutable
class MoveReviewInput {
  const MoveReviewInput({
    required this.mover,
    required this.playedMove,
    required this.linesBefore,
    this.linesAfter,
    this.isGameOverAfter = false,
    this.winnerAfter,
    this.isBook = false,
    this.isSacrifice = false,
    this.isRecapture = false,
    this.opponentPreviousClassification,
  });

  /// The side that played the move.
  final Side mover;

  /// The move played, in the notation of the engine: castling is the king moving two squares (see
  /// [SanMove.normalizeUci]), so that it can be compared to the moves of the lines.
  final UCIMove playedMove;

  /// The lines of the engine in the position before the move, best first.
  ///
  /// Two lines at least are needed to tell a great or brilliant move from a best one. Scores are
  /// from white's point of view, as everywhere in [PvData].
  final IList<PvData> linesBefore;

  /// The lines of the engine in the position after the move, best first.
  ///
  /// Only the first one is used. Not needed when the game is over after the move.
  final IList<PvData>? linesAfter;

  /// Whether the move ended the game: checkmate, stalemate or any other draw.
  final bool isGameOverAfter;

  /// The winner of the game when [isGameOverAfter], null for a draw.
  final Side? winnerAfter;

  /// Whether the move is part of the opening book.
  final bool isBook;

  /// Whether the move gives up material, see `isMaterialSacrifice`.
  final bool isSacrifice;

  /// Whether the move takes back on the square the opponent has just captured on. An obvious
  /// recapture is never great.
  final bool isRecapture;

  /// How the move of the opponent just before was judged, null for the first move.
  final MoveClassification? opponentPreviousClassification;
}

/// The verdict on a move, with the numbers it is based on.
@immutable
class MoveReview {
  const MoveReview({
    required this.classification,
    required this.winPercentBefore,
    required this.winPercentAfter,
  });

  final MoveClassification classification;

  /// The win percent of the player before the move, with the engine's best line.
  final double winPercentBefore;

  /// The win percent of the player after the move.
  final double winPercentAfter;

  /// How much win percent the move cost, never negative.
  double get winPercentLoss => math.max(0.0, winPercentBefore - winPercentAfter);
}

/// Judges moves by how much win percent they lose, with the help of the other lines of the engine.
///
/// The rules apply in this order, the first one that matches decides:
///
/// 1. A move of the opening book is [MoveClassification.book].
/// 2. Throwing away a forced mate, or losing [kMistakeMaxLoss] win percent or more, is a
///    [MoveClassification.blunder].
/// 3. Losing [kGoodMaxLoss] win percent or more right after a mistake or a blunder of the opponent,
///    from a position that was at least [kMissMinWinPercentBefore] win percent, is a
///    [MoveClassification.miss].
/// 4. The first choice of the engine is [MoveClassification.brilliant] if it is a sacrifice, great
///    if it is the only move, and [MoveClassification.best] otherwise. A move that ends the game is
///    never brilliant or great.
/// 5. Every other move is judged by what it loses: excellent, good, inaccuracy or mistake.
///
/// A move the engine ranks first is never counted as an error, even if the search that follows
/// it disagrees: the two searches do not go equally deep, and the difference is noise.
class MoveClassifier {
  const MoveClassifier();

  /// Judges a move, or returns null when the engine lines it needs are missing.
  MoveReview? classify(MoveReviewInput input) {
    final bestLine = input.linesBefore.firstOrNull;
    if (bestLine == null) return null;

    final mover = input.mover;
    final winBefore = winPercent(bestLine, mover);

    final lineAfter = input.linesAfter?.firstOrNull;
    final double winAfter;
    if (input.isGameOverAfter) {
      final winner = input.winnerAfter;
      winAfter = winner == null ? 50.0 : (winner == mover ? 100.0 : 0.0);
    } else if (lineAfter != null) {
      winAfter = winPercent(lineAfter, mover);
    } else {
      return null;
    }

    MoveReview review(MoveClassification classification) => MoveReview(
      classification: classification,
      winPercentBefore: winBefore,
      winPercentAfter: winAfter,
    );

    if (input.isBook) return review(MoveClassification.book);

    final playedIsBest = bestLine.moves.firstOrNull == input.playedMove;
    final rawLoss = math.max(0.0, winBefore - winAfter);
    final loss = playedIsBest ? 0.0 : rawLoss;

    final keepsMate = input.isGameOverAfter
        ? input.winnerAfter == mover
        : (lineAfter != null && _isMatingFor(lineAfter, mover));
    final threwAwayMate = !playedIsBest && _isMatingFor(bestLine, mover) && !keepsMate;

    if (threwAwayMate || loss >= kMistakeMaxLoss) return review(MoveClassification.blunder);

    final previous = input.opponentPreviousClassification;
    final opponentErred =
        previous == MoveClassification.mistake || previous == MoveClassification.blunder;
    if (opponentErred && loss >= kGoodMaxLoss && winBefore >= kMissMinWinPercentBefore) {
      return review(MoveClassification.miss);
    }

    if (playedIsBest) {
      final alternative = input.linesBefore.skip(1).firstOrNull;
      if (alternative != null && !input.isGameOverAfter) {
        final gap = winBefore - winPercent(alternative, mover);
        if (input.isSacrifice &&
            gap >= kBrilliantMinGap &&
            winAfter >= kBrilliantMinWinPercent &&
            rawLoss < kExcellentMaxLoss) {
          return review(MoveClassification.brilliant);
        }
        if (!input.isRecapture &&
            gap >= kGreatMinGap &&
            winBefore >= kGreatMinWinPercent &&
            rawLoss < kGoodMaxLoss) {
          return review(MoveClassification.great);
        }
      }
      return review(MoveClassification.best);
    }

    if (loss < kExcellentMaxLoss) return review(MoveClassification.excellent);
    if (loss < kGoodMaxLoss) return review(MoveClassification.good);
    if (loss < kInaccuracyMaxLoss) return review(MoveClassification.inaccuracy);
    return review(MoveClassification.mistake);
  }
}

/// Whether the line mates the opponent of [side]. Scores are from white's point of view.
bool _isMatingFor(PvData line, Side side) {
  final mate = line.mate;
  if (mate == null || mate == 0) return false;
  return (mate > 0) == (side == Side.white);
}
