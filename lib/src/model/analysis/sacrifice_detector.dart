import 'package:dartchess/dartchess.dart';

/// What a piece is worth when counting material, in pawns.
const Map<Role, int> _pieceValues = {
  Role.pawn: 1,
  Role.knight: 3,
  Role.bishop: 3,
  Role.rook: 5,
  Role.queen: 9,
  Role.king: 0,
};

/// How much material a move has to give up, in pawns, to be a sacrifice.
///
/// Two pawns is a piece for a pawn, or a rook for a minor piece. A pawn sacrifice is not enough.
const int kSacrificeMinNetLoss = 2;

/// How many captures on one square are followed before the exchange is considered over.
const int _kMaxExchangeDepth = 8;

/// Whether [move] gives up material in [before], for nothing that can be counted on the board.
///
/// The move is a sacrifice if the opponent can capture on the square the move goes to, and what
/// they win there, after every recapture, is at least [kSacrificeMinNetLoss] pawns more than the
/// move won itself. That covers a piece left to be taken, a piece offered for a cheaper one and an
/// exchange sacrifice, but not a trade of equal pieces.
///
/// Only the piece that moved is looked at: a piece that is left hanging elsewhere, or by a
/// discovered attack, is not found. What the sacrifice is worth is for the engine to say, not for
/// this: it only tells that material is given up. Only standard chess (and Chess960) is supported,
/// every variant answers false.
bool isMaterialSacrifice(Position before, Move move) {
  if (before.rule != Rule.chess) return false;
  if (move is! NormalMove || !before.isLegal(move)) return false;

  final after = before.playUnchecked(move);
  if (after.isGameOver) return false;

  final won = _materialSwing(before, after, before.turn);
  final lost = _bestExchange(after, move.to, _kMaxExchangeDepth);
  return won - lost <= -kSacrificeMinNetLoss;
}

/// The most the side to move of [position] can win by capturing on [target], and by what follows
/// there, never less than nothing: nobody has to capture.
///
/// Only legal moves are tried, so a piece that is pinned, or a king that would be taking into check,
/// does not take part in the exchange.
int _bestExchange(Position position, Square target, int depth) {
  if (depth == 0) return 0;

  final side = position.turn;
  var best = 0;
  for (final entry in position.legalMoves.entries) {
    for (final to in entry.value.squares) {
      if (to != target) continue;

      final plain = NormalMove(from: entry.key, to: to);
      final promotion = NormalMove(from: entry.key, to: to, promotion: Role.queen);
      final Move move;
      if (position.isLegal(plain)) {
        move = plain;
      } else if (position.isLegal(promotion)) {
        move = promotion;
      } else {
        continue;
      }
      final next = position.playUnchecked(move);

      // Not a capture, a pawn promoting on an empty square, say.
      if (_material(next, side.opposite) >= _material(position, side.opposite)) continue;

      final gain = _materialSwing(position, next, side) - _bestExchange(next, target, depth - 1);
      if (gain > best) best = gain;
    }
  }
  return best;
}

/// What [side] gained in material by going from [from] to [to], a promotion included.
int _materialSwing(Position from, Position to, Side side) {
  final own = _material(to, side) - _material(from, side);
  final theirs = _material(from, side.opposite) - _material(to, side.opposite);
  return own + theirs;
}

int _material(Position position, Side side) {
  var sum = 0;
  for (final entry in position.board.materialCount(side).entries) {
    sum += (_pieceValues[entry.key] ?? 0) * entry.value;
  }
  return sum;
}
