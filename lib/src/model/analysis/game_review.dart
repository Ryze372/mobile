import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:lichess_mobile/src/model/analysis/move_classifier.dart';
import 'package:lichess_mobile/src/model/analysis/sacrifice_detector.dart';
import 'package:lichess_mobile/src/model/common/eval.dart';
import 'package:lichess_mobile/src/model/common/uci.dart';
import 'package:meta/meta.dart';

/// Gives the engine lines of [position], which is reached by the moves of [path].
///
/// Null when the engine has nothing to say about it.
typedef ReviewLinesAnalyser = Future<IList<PvData>?> Function(Position position, UciPath path);

/// A move of the mainline, with the positions before and after it.
@immutable
class MainlineMove {
  const MainlineMove({
    required this.before,
    required this.after,
    required this.move,
    required this.path,
    required this.isBook,
  });

  /// The position the move is played from.
  final Position before;

  /// The position the move leads to.
  final Position after;

  /// The move played.
  final Move move;

  /// The path to [after].
  final UciPath path;

  /// Whether the move is known to the opening book, see [MoveReviewInput.isBook].
  final bool isBook;
}

/// A judged move of the mainline.
@immutable
class ReviewedMove {
  const ReviewedMove({
    required this.ply,
    required this.mover,
    required this.san,
    required this.review,
    required this.isBook,
  });

  /// The ply of the position after the move, which is also the ply of the tree node.
  final int ply;

  /// The side that played the move.
  final Side mover;

  /// The move in SAN notation.
  final String san;

  final MoveReview review;

  /// Whether the move was a book move, which is left out of the accuracy.
  final bool isBook;

  MoveClassification get classification => review.classification;
}

/// Runs the classifier over the mainline.
///
/// The engine is asked once for every position of the mainline, the start and every position
/// after a move, and each move is judged from the lines of the position before and after it. The
/// lines of the root are needed too: the first move can only be judged from there.
///
/// Positions that are game over have no lines and are not asked about: the classifier judges the
/// result instead. A move whose lines are missing is left out of the result.
///
/// [isCancelled] is checked between positions, and [onProgress] is told how many positions are
/// done out of how many.
Future<IList<ReviewedMove>> reviewMainline({
  required Position root,
  required IList<MainlineMove> moves,
  required ReviewLinesAnalyser analyse,
  bool Function()? isCancelled,
  void Function(int done, int total)? onProgress,
}) async {
  final positions = [root, ...moves.map((m) => m.after)];
  final paths = [UciPath.empty, ...moves.map((m) => m.path)];
  final total = positions.length;

  final lines = <IList<PvData>?>[];
  for (var k = 0; k < total; k++) {
    if (isCancelled?.call() == true) return const IListConst([]);
    final position = positions[k];
    lines.add(position.isGameOver ? null : await analyse(position, paths[k]));
    onProgress?.call(k + 1, total);
  }

  final classifier = const MoveClassifier();
  final reviewed = <ReviewedMove>[];
  MoveClassification? previous;

  for (var i = 0; i < moves.length; i++) {
    final mainline = moves[i];
    final before = mainline.before;
    final after = mainline.after;

    final isRecapture = i > 0 && _isRecaptureOf(moves[i - 1], mainline.move);

    final review = classifier.classify(
      MoveReviewInput(
        mover: before.turn,
        playedMove: mainline.move.uci,
        linesBefore: lines[i] ?? const IListConst([]),
        linesAfter: after.isGameOver ? null : lines[i + 1],
        isGameOverAfter: after.isGameOver,
        winnerAfter: after.outcome?.winner,
        isBook: mainline.isBook,
        isSacrifice: isMaterialSacrifice(before, mainline.move),
        isRecapture: isRecapture,
        opponentPreviousClassification: previous,
      ),
    );
    if (review == null) continue;

    reviewed.add(
      ReviewedMove(
        ply: after.ply,
        mover: before.turn,
        san: _sanOf(before, mainline.move),
        review: review,
        isBook: mainline.isBook,
      ),
    );
    previous = review.classification;
  }

  return reviewed.toIList();
}

/// Whether [move] takes back on the square where the move before it captured.
bool _isRecaptureOf(MainlineMove previous, Move move) {
  final previousMove = previous.move;
  final wasCapture = previous.before.board.pieceAt(previousMove.to) != null;
  return wasCapture && move.to == previousMove.to;
}

String _sanOf(Position before, Move move) {
  final (_, san) = before.makeSanUnchecked(move);
  return san;
}

/// The accuracy of one move, from the win percent it loses, in 0 to 100.
///
/// This is the per-move formula Lichess uses for its accuracy. Chess.com uses its own numbers,
/// so the values are not comparable.
double moveAccuracy(double winPercentLoss) {
  final value = 103.1668 * math.exp(-0.04354 * winPercentLoss) - 3.1669;
  return value.clamp(0.0, 100.0);
}

/// What one side did in a game review.
@immutable
class ReviewSideSummary {
  const ReviewSideSummary({required this.counts, required this.accuracy});

  /// How many moves got each classification, book moves included.
  final IMap<MoveClassification, int> counts;

  /// The average of [moveAccuracy] over the moves that are not book moves, null when there are
  /// none.
  final double? accuracy;

  int countOf(MoveClassification classification) => counts[classification] ?? 0;
}

typedef GameReviewSummary = ({ReviewSideSummary white, ReviewSideSummary black});

GameReviewSummary summarizeGameReview(IList<ReviewedMove> moves) {
  ReviewSideSummary summaryFor(Side side) {
    final mine = moves.where((m) => m.mover == side).toList();
    final counts = <MoveClassification, int>{};
    for (final move in mine) {
      counts[move.classification] = (counts[move.classification] ?? 0) + 1;
    }
    final scored = mine.where((m) => !m.isBook).toList();
    final accuracy = scored.isEmpty
        ? null
        : scored.map((m) => moveAccuracy(m.review.winPercentLoss)).reduce((a, b) => a + b) /
              scored.length;
    return ReviewSideSummary(counts: counts.toIMap(), accuracy: accuracy);
  }

  return (white: summaryFor(Side.white), black: summaryFor(Side.black));
}
