import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/analysis/analysis_controller.dart';
import 'package:lichess_mobile/src/model/analysis/game_review_provider.dart';
import 'package:lichess_mobile/src/widgets/game_review_summary.dart';
import 'package:material_ui/material_ui.dart';

/// The analysis tab that runs the game review and shows its summary.
class GameReviewTab extends ConsumerWidget {
  const GameReviewTab(this.options, {super.key});

  final AnalysisOptions options;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final review = ref.watch(gameReviewProvider(options));
    final notifier = ref.read(gameReviewProvider(options).notifier);

    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        if (review.isRunning) ...[
          Text('Analysing position ${review.done} of ${review.total}'),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: review.total == 0 ? null : review.done / review.total),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(onPressed: notifier.cancel, child: const Text('Cancel')),
          ),
        ] else
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: () => notifier.start(),
              child: Text(review.hasResult ? 'Analyse again' : 'Start game review'),
            ),
          ),
        if (review.hasResult) ...[
          const SizedBox(height: 16),
          GameReviewSummaryView(summary: review.summary),
        ],
      ],
    );
  }
}
