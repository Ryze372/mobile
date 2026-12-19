import 'package:dartchess/dartchess.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lichess_mobile/src/model/analysis/move_classifier.dart';
import 'package:lichess_mobile/src/model/common/eval.dart';

PvData _cp(String uci, int cp) => PvData(moves: IList([uci]), cp: cp);

PvData _mate(String uci, int mate) => PvData(moves: IList([uci]), mate: mate);

/// Classifies a move, with the engine lines given as [before] (best first) and [after].
MoveClassification? _classify({
  required String played,
  required List<PvData> before,
  PvData? after,
  Side mover = Side.white,
  bool isBook = false,
  bool isSacrifice = false,
  bool isRecapture = false,
  bool isGameOverAfter = false,
  Side? winnerAfter,
  MoveClassification? previous,
}) {
  return const MoveClassifier()
      .classify(
        MoveReviewInput(
          mover: mover,
          playedMove: played,
          linesBefore: before.toIList(),
          linesAfter: after == null ? null : IList([after]),
          isGameOverAfter: isGameOverAfter,
          winnerAfter: winnerAfter,
          isBook: isBook,
          isSacrifice: isSacrifice,
          isRecapture: isRecapture,
          opponentPreviousClassification: previous,
        ),
      )
      ?.classification;
}

void main() {
  // Reference values (white's point of view, win percent):
  //   cp +150 = 63.5, cp +100 = 59.1, cp +50 = 54.6, cp +40 = 53.7, cp +30 = 52.8,
  //   cp +20 = 51.8, cp 0 = 50, cp -50 = 45.4, cp -150 = 36.5, cp -300 = 24.9,
  //   cp -400 = 18.7, cp -500 = 13.7, mate in 1 = 99.9.

  group('MoveClassifier', () {
    final bestLine = _cp('e2e4', 50);
    final secondLine = _cp('d2d4', 30);

    test('the engine\'s first choice is best', () {
      expect(
        _classify(played: 'e2e4', before: [bestLine, secondLine], after: _cp('e2e4', 50)),
        MoveClassification.best,
      );
    });

    test('losing 2 to 5 win percent is good', () {
      expect(
        _classify(played: 'd2d4', before: [bestLine, secondLine], after: _cp('d2d4', 20)),
        MoveClassification.good,
      );
    });

    test('losing under 2 win percent is excellent', () {
      expect(
        _classify(played: 'd2d4', before: [bestLine, secondLine], after: _cp('d2d4', 40)),
        MoveClassification.excellent,
      );
    });

    test('losing 5 to 10 win percent is an inaccuracy', () {
      expect(
        _classify(played: 'd2d4', before: [bestLine, secondLine], after: _cp('d2d4', -50)),
        MoveClassification.inaccuracy,
      );
    });

    test('losing 10 to 20 win percent is a mistake', () {
      expect(
        _classify(played: 'd2d4', before: [bestLine, secondLine], after: _cp('d2d4', -150)),
        MoveClassification.mistake,
      );
    });

    test('losing 20 win percent or more is a blunder', () {
      expect(
        _classify(played: 'h2h4', before: [bestLine, secondLine], after: _cp('h2h4', -500)),
        MoveClassification.blunder,
      );
    });

    test('throwing away a forced mate is a blunder', () {
      expect(
        _classify(
          played: 'd2d4',
          before: [_mate('e2e4', 3), _cp('d2d4', 0)],
          after: _cp('d2d4', 0),
        ),
        MoveClassification.blunder,
      );
    });

    test('a move that keeps a forced mate is not a blunder', () {
      expect(
        _classify(
          played: 'd2d4',
          before: [_mate('e2e4', 3), _mate('d2d4', 5)],
          after: _mate('d2d4', 4),
        ),
        MoveClassification.excellent,
      );
    });

    test('the only move that keeps the game is great', () {
      expect(
        _classify(
          played: 'e2e4',
          before: [_cp('e2e4', 0), _cp('a2a3', -400)],
          after: _cp('e2e4', 0),
        ),
        MoveClassification.great,
      );
    });

    test('an obvious recapture is never great', () {
      expect(
        _classify(
          played: 'e2e4',
          before: [_cp('e2e4', 0), _cp('a2a3', -400)],
          after: _cp('e2e4', 0),
          isRecapture: true,
        ),
        MoveClassification.best,
      );
    });

    test('a sacrifice that holds and is clearly better than the alternative is brilliant', () {
      expect(
        _classify(
          played: 'e2e4',
          before: [_cp('e2e4', 0), _cp('a2a3', -300)],
          after: _cp('e2e4', 0),
          isSacrifice: true,
        ),
        MoveClassification.brilliant,
      );
    });

    test('a sacrifice that is no better than the alternative is only best', () {
      expect(
        _classify(
          played: 'e2e4',
          before: [_cp('e2e4', 0), _cp('a2a3', 0)],
          after: _cp('e2e4', 0),
          isSacrifice: true,
        ),
        MoveClassification.best,
      );
    });

    test('a book move is book, whatever its score', () {
      expect(
        _classify(
          played: 'h2h4',
          before: [bestLine, secondLine],
          after: _cp('h2h4', -500),
          isBook: true,
        ),
        MoveClassification.book,
      );
    });

    test('a loss of 5 win percent or more right after a blunder of the opponent is a miss', () {
      expect(
        _classify(
          played: 'h2h4',
          before: [_cp('e2e4', 150), _cp('d2d4', 100)],
          after: _cp('h2h4', 50),
          previous: MoveClassification.blunder,
        ),
        MoveClassification.miss,
      );
    });

    test('no miss from a position that is not yet winning enough', () {
      expect(
        _classify(
          played: 'd2d4',
          before: [bestLine, secondLine],
          after: _cp('d2d4', -50),
          previous: MoveClassification.blunder,
        ),
        MoveClassification.inaccuracy,
      );
    });

    test('a checkmate played is best', () {
      expect(
        _classify(
          played: 'e2e4',
          before: [_mate('e2e4', 1), _cp('d2d4', 0)],
          isGameOverAfter: true,
          winnerAfter: Side.white,
        ),
        MoveClassification.best,
      );
    });

    test('for black the same losses are classified the same way', () {
      expect(
        _classify(
          played: 'a7a6',
          mover: Side.black,
          before: [_cp('e7e5', -50), _cp('d7d5', -30)],
          after: _cp('a7a6', 0),
        ),
        MoveClassification.good,
      );
    });

    test('no lines before the move means no verdict', () {
      expect(_classify(played: 'e2e4', before: const [], after: _cp('e2e4', 0)), isNull);
    });
  });

  group('MoveClassification', () {
    test('errors are inaccuracy, mistake, blunder and miss', () {
      expect(MoveClassification.inaccuracy.isError, isTrue);
      expect(MoveClassification.mistake.isError, isTrue);
      expect(MoveClassification.blunder.isError, isTrue);
      expect(MoveClassification.miss.isError, isTrue);
      expect(MoveClassification.best.isError, isFalse);
      expect(MoveClassification.brilliant.isError, isFalse);
    });
  });
}
