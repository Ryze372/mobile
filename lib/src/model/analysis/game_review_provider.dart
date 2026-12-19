import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/analysis/analysis_controller.dart';
import 'package:lichess_mobile/src/model/analysis/game_review.dart';
import 'package:lichess_mobile/src/model/analysis/move_classifier.dart';
import 'package:lichess_mobile/src/model/common/eval.dart';
import 'package:lichess_mobile/src/model/common/node.dart';
import 'package:lichess_mobile/src/model/common/uci.dart';
import 'package:lichess_mobile/src/model/engine/engine_budget.dart';
import 'package:lichess_mobile/src/model/engine/evaluation_preferences.dart';
import 'package:lichess_mobile/src/model/engine/position_evaluator.dart';
import 'package:lichess_mobile/src/model/engine/work.dart';
import 'package:meta/meta.dart';

/// How long the engine searches each position of a game review.
///
/// The engine is stopped after this, whatever depth it has reached. If nothing is found by then, the
/// search is given one more time before the position is left out.
const Duration kReviewSearchTime = Duration(milliseconds: 1500);

/// The number of lines the engine computes for each position of a review.
///
/// Two are needed to tell a best move from a great or brilliant one.
const int kReviewMultiPv = 2;

@immutable
class GameReviewState {
  const GameReviewState({
    required this.isRunning,
    required this.done,
    required this.total,
    required this.moves,
  });

  const GameReviewState.idle()
    : isRunning = false,
      done = 0,
      total = 0,
      moves = const IListConst([]);

  /// Whether a review is being computed.
  final bool isRunning;

  /// How many positions are done, out of [total].
  final int done;
  final int total;

  /// The judged moves of the mainline, empty until the review is finished.
  final IList<ReviewedMove> moves;

  /// Whether a finished review is available.
  bool get hasResult => !isRunning && total > 0;

  /// The classification of each judged move, by the ply of the position after it.
  IMap<int, MoveClassification> get classificationByPly => {
    for (final move in moves) move.ply: move.classification,
  }.toIMap();

  GameReviewSummary get summary => summarizeGameReview(moves);

  GameReviewState copyWithProgress({required int done, required int total}) => GameReviewState(
    isRunning: isRunning,
    done: done,
    total: total,
    moves: moves,
  );
}

/// Runs and keeps the game review of one analysis.
///
/// The review walks the mainline of the analysis tree, which is the moves of the game as they are
/// shown in the tree. It is cancelled when the screen is left.
final gameReviewProvider = NotifierProvider.autoDispose
    .family<GameReviewNotifier, GameReviewState, AnalysisOptions>(
      GameReviewNotifier.new,
      name: 'GameReviewProvider',
    );

class GameReviewNotifier(final AnalysisOptions options) extends Notifier<GameReviewState> {
  bool _cancelled = false;

  @override
  GameReviewState build() {
    ref.onDispose(() {
      _cancelled = true;
    });
    return const GameReviewState.idle();
  }

  /// Starts the review of the mainline, unless one is running already.
  Future<void> start() async {
    if (state.isRunning) return;

    final analysisState = ref.read(analysisControllerProvider(options)).requireValue;
    final tree = ref.read(analysisControllerProvider(options).notifier).fullTree;
    final context = analysisState.evaluationContext;

    final moves = _mainlineMoves(tree);
    final total = moves.length + 1;

    _cancelled = false;
    state = GameReviewState(isRunning: true, done: 0, total: total, moves: const IListConst([]));

    final evaluator = ref.read(positionEvaluatorProvider(context).notifier);
    final keepEvaluatorAlive = ref.listen(positionEvaluatorProvider(context), (_, _) {});
    final budget = ref.read(engineBudgetProvider);
    final threads = budget.analysisThreads(
      ref.read(engineEvaluationPreferencesProvider).numEngineCores,
    );

    Future<IList<PvData>?> analyse(Position position, UciPath path) {
      final work = EvalWork(
        id: context.id,
        variant: context.variant,
        threads: threads,
        path: path,
        searchTime: kReviewSearchTime,
        multiPv: kReviewMultiPv,
        threatMode: false,
        initialPosition: context.initialPosition,
        steps: tree.branchesOn(path).map(Step.fromNode).toIList(),
      );
      return _searchLines(evaluator, work);
    }

    IList<ReviewedMove> reviewed = const IListConst([]);
    try {
      reviewed = await reviewMainline(
        root: tree.position,
        moves: moves,
        analyse: analyse,
        isCancelled: () => _cancelled,
        onProgress: (done, total) {
          if (ref.mounted) state = state.copyWithProgress(done: done, total: total);
        },
      );
    } finally {
      keepEvaluatorAlive.close();
      evaluator.stop();
    }

    if (!ref.mounted) return;
    state = GameReviewState(
      isRunning: false,
      done: total,
      total: total,
      moves: _cancelled ? const IListConst([]) : reviewed,
    );
  }

  /// Stops a running review. Its positions are not kept.
  void cancel() {
    _cancelled = true;
  }

  /// Walks the mainline of [tree] and returns its moves, with the positions around them.
  IList<MainlineMove> _mainlineMoves(Root tree) {
    final moves = <MainlineMove>[];
    var path = UciPath.empty;
    var before = tree.position;
    for (final branch in tree.mainline) {
      path = path + branch.id;
      moves.add(
        MainlineMove(
          before: before,
          after: branch.position,
          move: branch.sanMove.move,
          path: path,
          isBook: branch.opening != null,
        ),
      );
      before = branch.position;
    }
    return moves.toIList();
  }
}

/// Searches [work] for [kReviewSearchTime] and returns the lines the engine has at the end.
///
/// The evaluation stream does not end by itself, so the search is stopped on a timer. If the engine
/// has no lines yet, the search is given one more [kReviewSearchTime] before giving up.
Future<IList<PvData>?> _searchLines(PositionEvaluator evaluator, EvalWork work) {
  final completer = Completer<IList<PvData>?>();
  LocalEval? latest;
  var extended = false;
  late final StreamSubscription<EvalResult> subscription;
  Timer? timer;

  void finish() {
    if (completer.isCompleted) return;
    timer?.cancel();
    subscription.cancel();
    evaluator.stop();
    final pvs = latest?.pvs;
    completer.complete(pvs != null && pvs.isNotEmpty ? pvs : null);
  }

  void onTimeout() {
    if (latest == null && !extended) {
      extended = true;
      timer = Timer(kReviewSearchTime, onTimeout);
      return;
    }
    finish();
  }

  subscription = evaluator.evaluate(work).listen((result) {
    latest = result.$2;
  });
  timer = Timer(kReviewSearchTime, onTimeout);

  return completer.future;
}
