import 'package:dartchess/dartchess.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lichess_mobile/src/model/analysis/game_review.dart';
import 'package:lichess_mobile/src/model/analysis/move_classifier.dart';
import 'package:lichess_mobile/src/model/common/eval.dart';
import 'package:lichess_mobile/src/model/common/uci.dart';

PvData _cp(String uci, int cp) => PvData(moves: IList([uci]), cp: cp);

ReviewedMove _reviewed({
  required Side mover,
  required MoveClassification classification,
  double loss = 0,
  bool isBook = false,
}) {
  return ReviewedMove(
    ply: 1,
    mover: mover,
    san: 'e4',
    review: MoveReview(
      classification: classification,
      winPercentBefore: 50,
      winPercentAfter: 50 - loss,
    ),
    isBook: isBook,
  );
}

void main() {
  group('moveAccuracy', () {
    test('a move that loses nothing is 100 %', () {
      expect(moveAccuracy(0), closeTo(100.0, 0.01));
    });

    test('losing 10 win percent is about 64 %', () {
      expect(moveAccuracy(10), closeTo(63.6, 0.1));
    });

    test('is never below 0 %', () {
      expect(moveAccuracy(1000), 0.0);
    });
  });

  group('summarizeGameReview', () {
    test('counts each side and leaves book moves out of the accuracy', () {
      final moves = [
        _reviewed(mover: Side.white, classification: MoveClassification.best),
        _reviewed(mover: Side.white, classification: MoveClassification.blunder, loss: 40),
        _reviewed(
          mover: Side.white,
          classification: MoveClassification.book,
          isBook: true,
        ),
        _reviewed(mover: Side.black, classification: MoveClassification.inaccuracy, loss: 7),
      ].toIList();

      final summary = summarizeGameReview(moves);

      expect(summary.white.countOf(MoveClassification.best), 1);
      expect(summary.white.countOf(MoveClassification.blunder), 1);
      expect(summary.white.countOf(MoveClassification.book), 1);
      expect(summary.black.countOf(MoveClassification.inaccuracy), 1);
      expect(summary.black.countOf(MoveClassification.best), 0);

      // (100 for the best move + about 14.9 for the blunder) / 2, the book move is not counted.
      expect(summary.white.accuracy, closeTo(57.45, 0.1));
      expect(summary.black.accuracy, closeTo(moveAccuracy(7), 0.01));
    });

    test('has no accuracy for a side without moves', () {
      final summary = summarizeGameReview(const IListConst([]));
      expect(summary.white.accuracy, isNull);
      expect(summary.black.accuracy, isNull);
    });
  });

  group('reviewMainline', () {
    test('judges the one move of a game from the lines before and after it', () async {
      final root = Chess.initial;
      final move = Move.parse('e2e4')!;
      final mainline = MainlineMove(
        before: root,
        after: root.playUnchecked(move),
        move: move,
        path: UciPath.fromUciMoves(['e2e4']),
        isBook: false,
      );

      final reviewed = await reviewMainline(
        root: root,
        moves: IList([mainline]),
        analyse: (position, path) async {
          if (position.ply == 0) {
            return IList([_cp('e2e4', 0), _cp('d2d4', 0)]);
          }
          return IList([_cp('e7e5', 0)]);
        },
      );

      expect(reviewed.length, 1);
      expect(reviewed.first.san, 'e4');
      expect(reviewed.first.ply, 1);
      expect(reviewed.first.mover, Side.white);
      expect(reviewed.first.classification, MoveClassification.best);
    });

    test('leaves a move out when the engine has no lines for the position before it', () async {
      final root = Chess.initial;
      final move = Move.parse('e2e4')!;
      final mainline = MainlineMove(
        before: root,
        after: root.playUnchecked(move),
        move: move,
        path: UciPath.fromUciMoves(['e2e4']),
        isBook: false,
      );

      final reviewed = await reviewMainline(
        root: root,
        moves: IList([mainline]),
        analyse: (position, path) async => null,
      );

      expect(reviewed, isEmpty);
    });

    test('returns nothing when cancelled', () async {
      final root = Chess.initial;
      final move = Move.parse('e2e4')!;
      final mainline = MainlineMove(
        before: root,
        after: root.playUnchecked(move),
        move: move,
        path: UciPath.fromUciMoves(['e2e4']),
        isBook: false,
      );

      final reviewed = await reviewMainline(
        root: root,
        moves: IList([mainline]),
        analyse: (position, path) async => IList([_cp('e7e5', 0)]),
        isCancelled: () => true,
      );

      expect(reviewed, isEmpty);
    });
  });
}
