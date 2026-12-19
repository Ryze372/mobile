import 'package:lichess_mobile/src/model/analysis/game_review.dart';
import 'package:lichess_mobile/src/model/analysis/move_classifier.dart';
import 'package:lichess_mobile/src/widgets/game_review_badge.dart';
import 'package:material_ui/material_ui.dart';

/// Counts of each classification for both sides, with the accuracy of each side.
class const GameReviewSummaryView({required final GameReviewSummary summary, super.key})
    extends StatelessWidget {
  /// In the order they are listed in the summary.
  static const _rows = [
    MoveClassification.brilliant,
    MoveClassification.great,
    MoveClassification.best,
    MoveClassification.excellent,
    MoveClassification.good,
    MoveClassification.inaccuracy,
    MoveClassification.mistake,
    MoveClassification.blunder,
    MoveClassification.miss,
    MoveClassification.book,
  ];

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge;
    final white = summary.white;
    final black = summary.black;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('White', style: style, textAlign: TextAlign.center)),
            const SizedBox(width: 80),
            Expanded(child: Text('Black', style: style, textAlign: TextAlign.center)),
          ],
        ),
        const Divider(),
        _AccuracyRow(white: white.accuracy, black: black.accuracy),
        for (final classification in _rows)
          _CountRow(
            classification: classification,
            white: white.countOf(classification),
            black: black.countOf(classification),
          ),
      ],
    );
  }
}

class const _AccuracyRow({required final double? white, required final double? black})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium;
    return Row(
      children: [
        Expanded(
          child: Text(
            white == null ? '–' : '${white!.round()}%',
            style: style,
            textAlign: TextAlign.center,
          ),
        ),
        SizedBox(
          width: 80,
          child: Text('Accuracy', textAlign: TextAlign.center, style: style),
        ),
        Expanded(
          child: Text(
            black == null ? '–' : '${black!.round()}%',
            style: style,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

class const _CountRow({
  required final MoveClassification classification,
  required final int white,
  required final int black,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final badge = reviewBadgeOf(classification);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        children: [
          Expanded(child: Text('$white', textAlign: TextAlign.center)),
          SizedBox(
            width: 80,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (badge != null)
                  Text(badge.symbol, style: TextStyle(color: badge.color, fontWeight: .bold)),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    reviewLabelOf(classification),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: Text('$black', textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}
