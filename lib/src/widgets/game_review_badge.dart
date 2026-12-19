import 'package:lichess_mobile/src/model/analysis/move_classifier.dart';
import 'package:lichess_mobile/src/styles/lichess_colors.dart';
import 'package:material_ui/material_ui.dart';

/// The symbol and color a move is marked with in a game review.
typedef ReviewBadge = ({String symbol, Color color});

/// The badge of a classification, or null for the classifications that are not marked (excellent
/// and good moves are the normal case and would clutter the board).
ReviewBadge? reviewBadgeOf(MoveClassification classification) => switch (classification) {
  .book => (symbol: 'B', color: Colors.brown),
  .brilliant => (symbol: '!!', color: Colors.teal),
  .great => (symbol: '!', color: Colors.blue),
  .best => (symbol: '★', color: Colors.green),
  .excellent || .good => null,
  .inaccuracy => (symbol: '?!', color: LichessColors.inaccuracy),
  .mistake => (symbol: '?', color: LichessColors.mistake),
  .blunder => (symbol: '??', color: LichessColors.blunder),
  .miss => (symbol: '×', color: Colors.purple),
};

/// The name of a classification, as shown in the review summary.
String reviewLabelOf(MoveClassification classification) => switch (classification) {
  .book => 'Book',
  .brilliant => 'Brilliant',
  .great => 'Great',
  .best => 'Best',
  .excellent => 'Excellent',
  .good => 'Good',
  .inaccuracy => 'Inaccuracy',
  .mistake => 'Mistake',
  .blunder => 'Blunder',
  .miss => 'Missed win',
};
