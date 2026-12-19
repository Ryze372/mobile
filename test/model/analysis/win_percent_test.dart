import 'package:dartchess/dartchess.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lichess_mobile/src/model/analysis/win_percent.dart';
import 'package:lichess_mobile/src/model/common/eval.dart';

PvData _cp(int cp) => PvData(moves: const IListConst([]), cp: cp);

PvData _mate(int mate) => PvData(moves: const IListConst([]), mate: mate);

void main() {
  group('winPercent', () {
    test('is 50 % at equal material', () {
      expect(winPercent(_cp(0), Side.white), closeTo(50.0, 0.01));
    });

    test('one pawn up is about 59 %', () {
      expect(winPercent(_cp(100), Side.white), closeTo(59.1, 0.1));
    });

    test('three pawns up is about 75 %', () {
      expect(winPercent(_cp(300), Side.white), closeTo(75.1, 0.1));
    });

    test('is the mirror image for the other side', () {
      expect(winPercent(_cp(100), Side.black), closeTo(40.9, 0.1));
      expect(
        winPercent(_cp(100), Side.white) + winPercent(_cp(100), Side.black),
        closeTo(100.0, 0.01),
      );
    });

    test('a mate for the side is nearly 100 %', () {
      expect(winPercent(_mate(1), Side.white), closeTo(99.9, 0.1));
    });

    test('a mate against the side is nearly 0 %', () {
      expect(winPercent(_mate(-1), Side.white), closeTo(0.1, 0.1));
    });

    test('a mate further away is worth less than a nearer one', () {
      expect(winPercent(_mate(10), Side.white), lessThan(winPercent(_mate(1), Side.white)));
    });

    test('scores beyond ten pawns are clamped', () {
      expect(
        winPercent(_cp(5000), Side.white),
        closeTo(winPercent(_cp(1000), Side.white), 1e-9),
      );
    });

    test('a line without a score is 50 %', () {
      expect(
        winPercent(const PvData(moves: IListConst([])), Side.white),
        closeTo(50.0, 0.01),
      );
    });
  });
}
