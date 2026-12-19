import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lichess_mobile/src/model/analysis/sacrifice_detector.dart';

Position _position(String fen) => Chess.fromSetup(Setup.parseFen(fen));

void main() {
  group('isMaterialSacrifice', () {
    test('a queen put where a pawn takes it is a sacrifice', () {
      // Black pawn on c7 attacks d6, where the white queen goes.
      final position = _position('4k3/2p5/8/8/8/8/8/3QK3 w - - 0 1');
      expect(isMaterialSacrifice(position, Move.parse('d1d6')!), isTrue);
    });

    test('a quiet move to a safe square is not a sacrifice', () {
      final position = _position('4k3/2p5/8/8/8/8/8/3QK3 w - - 0 1');
      expect(isMaterialSacrifice(position, Move.parse('d1d2')!), isFalse);
    });

    test('a trade of equal pieces is not a sacrifice', () {
      // Qxd5 and cxd5 are a queen for a queen.
      final position = _position('4k3/8/2p5/3q4/8/8/8/3QK3 w - - 0 1');
      expect(isMaterialSacrifice(position, Move.parse('d1d5')!), isFalse);
    });

    test('winning a free queen is not a sacrifice', () {
      final position = _position('4k3/8/8/3q4/8/8/8/3QK3 w - - 0 1');
      expect(isMaterialSacrifice(position, Move.parse('d1d5')!), isFalse);
    });
  });
}
