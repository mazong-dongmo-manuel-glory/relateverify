import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';
import 'package:path/path.dart' as p;

import '../ffi/go_engine.dart';
import '../../ui/presentation/app_language.dart';
import '../../data/models/graphrag.dart';

class AgentTurnUpdate {
  final String question;
  final String answerText;
  final String toolUsed;
  final String cypher;
  final String verdict;
  final List<String> citations;
  final List<String> graphPaths;
  final int graphMs;
  final int llmMs;
  final bool isStreaming;
  final String modelName;
  final GraphNeighborhood? evidenceGraph;

  const AgentTurnUpdate({
    required this.question,
    required this.answerText,
    required this.toolUsed,
    required this.cypher,
    required this.verdict,
    required this.citations,
    required this.graphPaths,
    required this.graphMs,
    required this.llmMs,
    required this.isStreaming,
    required this.modelName,
    this.evidenceGraph,
  });
}

enum AgentModelState { idle, loading, ready, unavailable }

/// The UI installs the local model, while all retrieval, ADK orchestration,
/// inference and evidence linking run in the embedded Go process.
class RelateAgentService {
  static final RelateAgentService instance = RelateAgentService._internal();
  RelateAgentService._internal();

  static const String _modelFileName = 'gemma-4-E2B-it.litertlm';
  static const int _expectedSizeBytes = 2588147712;

  /// How long a `.part` download marker may stay unchanged before it is
  /// treated as abandoned rather than still being written.
  static const Duration _stalledDownloadTimeout = Duration(seconds: 20);

  final ValueNotifier<int?> installProgress = ValueNotifier<int?>(null);
  final ValueNotifier<String> statusLabel = ValueNotifier<String>(
    tr('Preparing the archives…', 'Préparation des archives…'),
  );

  /// Where the local model stands; drives the assistant's status banner.
  final ValueNotifier<AgentModelState> modelState =
      ValueNotifier<AgentModelState>(AgentModelState.idle);

  Future<bool>? _initializing;
  String? _error;

  bool get isModelLoaded => modelState.value == AgentModelState.ready;
  bool get isLoading => modelState.value == AgentModelState.loading;
  String? get loadError => _error;
  String get modelLabel =>
      tr('Archive assistant · Gemma', 'Assistant des archives · Gemma');

  Future<File?> _findPreStagedModelFile() async {
    final execDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = <String>[
      p.normalize(
        p.join(Directory.current.path, 'data', 'models', _modelFileName),
      ),
      p.normalize(
        p.join(Directory.current.path, '..', 'data', 'models', _modelFileName),
      ),
      p.normalize(p.join(execDir, 'models', _modelFileName)),
    ];
    for (final candidate in candidates) {
      await _waitForDownload(File('$candidate.part'));
      final file = File(candidate);
      if (await file.exists() && await file.length() == _expectedSizeBytes) {
        return file;
      }
    }
    return null;
  }

  /// Waits while another process is still writing [part]. A marker left behind
  /// by an interrupted download never grows, so it is given up on after
  /// [_stalledDownloadTimeout] instead of being waited on forever.
  Future<void> _waitForDownload(File part) async {
    var lastLength = -1;
    var lastGrowth = DateTime.now();
    while (await part.exists()) {
      final int length;
      try {
        length = await part.length();
      } on FileSystemException {
        return; // Renamed to its final name between the two calls.
      }
      final now = DateTime.now();
      if (length != lastLength) {
        lastLength = length;
        lastGrowth = now;
      } else if (now.difference(lastGrowth) >= _stalledDownloadTimeout) {
        return;
      }
      installProgress.value = ((length * 100) ~/ _expectedSizeBytes).clamp(
        0,
        99,
      );
      statusLabel.value = tr(
        'Preparing Gemma: ${installProgress.value}%',
        'Préparation de Gemma : ${installProgress.value}%',
      );
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }

  String _liteRtLibraryPath() {
    final execDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = Platform.isMacOS
        ? <String>[
            p.normalize(
              p.join(
                execDir,
                '..',
                'Frameworks',
                'LiteRtLm.framework',
                'Versions',
                'A',
                'LiteRtLm',
              ),
            ),
            p.normalize(
              p.join(
                execDir,
                '..',
                'Frameworks',
                'LiteRtLm.framework',
                'LiteRtLm',
              ),
            ),
          ]
        : Platform.isWindows
        ? <String>[p.join(execDir, 'LiteRtLm.dll'), 'LiteRtLm.dll']
        : <String>[
            p.join(execDir, 'libLiteRtLm.so'),
            p.join(execDir, 'lib', 'libLiteRtLm.so'),
            'libLiteRtLm.so',
          ];
    for (final candidate in candidates) {
      if (candidate.contains(Platform.pathSeparator) &&
          File(candidate).existsSync()) {
        return candidate;
      }
    }
    return candidates.last;
  }

  /// Installs and loads the local Gemma model. Completes with whether the
  /// model is usable and never throws: the failure is kept in [loadError] and
  /// reflected in [modelState]. A failed attempt is not repeated on its own
  /// (each one may restart a multi-gigabyte download); pass [retry] to try again.
  Future<bool> ensureInitialized({bool retry = false}) {
    if (isModelLoaded) return Future.value(true);
    final running = _initializing;
    if (running != null) return running;
    if (modelState.value == AgentModelState.unavailable && !retry) {
      return Future.value(false);
    }
    final attempt = _loadModel();
    _initializing = attempt;
    return attempt.whenComplete(() => _initializing = null);
  }

  Future<bool> _loadModel() async {
    _error = null;
    installProgress.value = null;
    modelState.value = AgentModelState.loading;
    try {
      final modelFile = await _findPreStagedModelFile();
      if (!await FlutterEdgeAi.isModelInstalled(_modelFileName)) {
        if (modelFile != null) {
          statusLabel.value = tr(
            'Installing Gemma locally…',
            'Installation locale de Gemma…',
          );
          await FlutterEdgeAi.installModel(
            modelType: ModelType.gemma4,
            fileType: ModelFileType.litertlm,
          ).fromFile(modelFile.path).install();
        } else {
          statusLabel.value = tr(
            'Downloading Gemma…',
            'Téléchargement de Gemma…',
          );
          await FlutterEdgeAi.installModelFromCatalog(
            LiteRtLmModels.gemma4E2bIt.generic,
          ).withProgress((percent) {
            installProgress.value = percent;
            statusLabel.value = tr(
              'Preparing Gemma: $percent%',
              'Préparation de Gemma : $percent%',
            );
          }).install();
        }
      }
      final installedPath = await FlutterEdgeAi.getModelPath(_modelFileName);
      if (!await File(installedPath).exists()) {
        throw StateError(
          tr(
            'The local Gemma model is not available.',
            'Le modèle local Gemma n’est pas disponible.',
          ),
        );
      }
      statusLabel.value = tr('Loading Gemma…', 'Chargement de Gemma…');
      // Loading the weights takes seconds: keep it off the UI isolate.
      final result = await GoEmbeddedEngine.instance.invoke(
        EngineCall.initializeAgent,
        [installedPath, _liteRtLibraryPath()],
      );
      if (result is! Map<String, dynamic> || result.containsKey('error')) {
        throw StateError(
          result is Map<String, dynamic>
              ? result['error'].toString()
              : tr(
                  'Unexpected response from the local engine.',
                  'Réponse inattendue du moteur local.',
                ),
        );
      }
      installProgress.value = 100;
      statusLabel.value = tr('Archives ready', 'Archives prêtes');
      modelState.value = AgentModelState.ready;
      return true;
    } catch (error) {
      _error = error.toString();
      debugPrint('Local Gemma unavailable: $error');
      installProgress.value = null;
      statusLabel.value = tr(
        'Local assistant unavailable',
        'Assistant local indisponible',
      );
      modelState.value = AgentModelState.unavailable;
      return false;
    }
  }

  /// Answers [question] from the archives. With Gemma loaded the answer is
  /// written by the local model from the retrieved evidence; without it the
  /// same evidence is returned with the engine's own factual summary.
  Stream<AgentTurnUpdate> askAgentStream(
    String question, {
    bool useNativeToolCalling = false,
  }) async* {
    final q = question.trim();
    if (q.isEmpty) return;
    // A model that is still downloading or loading must not hold the question
    // back: the archives can already answer on their own.
    final withModel = !isLoading && await ensureInitialized();
    final label = withModel
        ? modelLabel
        : tr('Archive search', 'Recherche dans les archives');
    yield AgentTurnUpdate(
      question: q,
      answerText: tr(
        'Searching the archives and preparing the sources…',
        'Recherche dans les archives et préparation des sources…',
      ),
      toolUsed: tr('Archive search', 'Recherche dans les archives'),
      cypher: '',
      verdict: 'SEARCHING',
      citations: const [],
      graphPaths: const [],
      graphMs: 0,
      llmMs: 0,
      isStreaming: true,
      modelName: label,
    );

    final timer = Stopwatch()..start();
    final pack = await GoEmbeddedEngine.instance.invoke(
      withModel ? EngineCall.askAgent : EngineCall.retrieveAgentContext,
      [q],
    );
    timer.stop();
    if (pack is! Map<String, dynamic>) {
      throw StateError(
        tr(
          'Unexpected response from the archive engine.',
          'Réponse inattendue du moteur d’archives.',
        ),
      );
    }
    if (pack.containsKey('error')) throw StateError(pack['error'].toString());
    final graph = pack['subgraph'];
    final answer = (pack['answer'] as String?)?.trim() ?? '';
    yield AgentTurnUpdate(
      question: q,
      answerText: answer.isNotEmpty
          ? answer
          : (pack['fallback_summary'] as String? ?? ''),
      toolUsed: (pack['tool_used'] as String?) ?? 'archive_search',
      cypher: (pack['cypher'] as String?) ?? '',
      verdict: (pack['verdict'] as String?) ?? 'VERIFIED',
      citations:
          (pack['citations'] as List<dynamic>?)
              ?.map((item) => item.toString())
              .toList() ??
          const [],
      graphPaths:
          (pack['graph_paths'] as List<dynamic>?)
              ?.map((item) => item.toString())
              .toList() ??
          const [],
      graphMs: (pack['execution_ms'] as num?)?.toInt() ?? 0,
      llmMs: timer.elapsedMilliseconds,
      isStreaming: false,
      modelName: label,
      evidenceGraph: graph is Map<String, dynamic>
          ? GraphNeighborhood.fromJson(graph)
          : null,
    );
  }

  Future<void> dispose() async {
    modelState.value = AgentModelState.idle;
  }
}
