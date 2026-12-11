import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

// C-ABI signatures exported by cmd/embedded/main.go (100% in-process FFI, zero HTTP)
typedef InitEmbeddedDBC = Int32 Function(Pointer<Utf8> dbPath);
typedef InitEmbeddedDBDart = int Function(Pointer<Utf8> dbPath);
typedef InitAgentModelC = Pointer<Utf8> Function(
  Pointer<Utf8> modelPath,
  Pointer<Utf8> libraryPath,
);
typedef InitAgentModelDart = Pointer<Utf8> Function(
  Pointer<Utf8> modelPath,
  Pointer<Utf8> libraryPath,
);

typedef QueryJSONC = Pointer<Utf8> Function(Pointer<Utf8> input);
typedef QueryJSONDart = Pointer<Utf8> Function(Pointer<Utf8> input);

typedef RouteFlowsC = Pointer<Utf8> Function(Int32 yearMin, Int32 yearMax);
typedef RouteFlowsDart = Pointer<Utf8> Function(int yearMin, int yearMax);

typedef SearchGraphC = Pointer<Utf8> Function(Pointer<Utf8> query, Int32 limit);
typedef SearchGraphDart = Pointer<Utf8> Function(
  Pointer<Utf8> query,
  int limit,
);

typedef NoArgJSONC = Pointer<Utf8> Function();
typedef NoArgJSONDart = Pointer<Utf8> Function();

typedef FreeCStringC = Void Function(Pointer<Utf8> str);
typedef FreeCStringDart = void Function(Pointer<Utf8> str);

/// Engine entry points that can be dispatched to a background isolate with
/// [GoEmbeddedEngine.invoke].
enum EngineCall {
  queryVoyages,
  queryPersons,
  routeFlows,
  timelineMetrics,
  graphRag,
  semanticSearch,
  verifyClaim,
  retrieveAgentContext,
  askAgent,
  initializeAgent,
  executeCypher,
  shortestPath,
  expandGraph,
  searchGraph,
  stats,
  archiveMapData,
}

/// Background-isolate entry point for [GoEmbeddedEngine.invoke]. The Go store
/// is process-wide, so the worker only binds the already-loaded library, makes
/// the call and decodes the JSON away from the UI isolate.
Object? _invokeOnWorker((String, EngineCall, List<Object?>) request) {
  final (dbPath, call, args) = request;
  final engine = GoEmbeddedEngine.instance.._attach(dbPath);
  return jsonDecode(engine.invokeDirect(call, args));
}

/// 100% In-Process Go + Relate (.rl) Embedded Desktop Engine over `dart:ffi`.
/// Zero HTTP server, zero localhost socket, zero cloud dependency across macOS, Windows, and Linux.
class GoEmbeddedEngine {
  static final GoEmbeddedEngine instance = GoEmbeddedEngine._internal();
  GoEmbeddedEngine._internal();

  DynamicLibrary? _lib;
  InitEmbeddedDBDart? _initDB;
  InitAgentModelDart? _initAgentModel;
  QueryJSONDart? _askAgent;
  QueryJSONDart? _queryVoyages;
  QueryJSONDart? _queryPersons;
  RouteFlowsDart? _getRouteFlows;
  NoArgJSONDart? _getTimelineMetrics;
  QueryJSONDart? _executeGraphRAG;
  QueryJSONDart? _semanticSearch;
  QueryJSONDart? _verifyClaim;
  QueryJSONDart? _retrieveAgentContext;
  QueryJSONDart? _executeCypher;
  QueryJSONDart? _shortestPath;
  QueryJSONDart? _expandGraph;
  SearchGraphDart? _searchGraph;
  NoArgJSONDart? _getStats;
  NoArgJSONDart? _getArchiveMapData;
  FreeCStringDart? _freeCString;

  bool _initialized = false;
  String _resolvedDbPath = '';

  bool get isInitialized => _initialized;
  String get dbPath => _resolvedDbPath;

  Future<String> _resolveDatabasePath() async {
    final execDir = File(Platform.resolvedExecutable).parent.path;
    final directCandidates = <String>[
      // Direct repo / desktop bundle paths (zero copy when present)
      p.normalize(
        p.join(Directory.current.path, 'data', 'slavery_archives_enriched.rl'),
      ),
      p.normalize(
        p.join(
          Directory.current.path,
          '..',
          'data',
          'slavery_archives_enriched.rl',
        ),
      ),
      p.normalize(p.join(execDir, 'data', 'slavery_archives_enriched.rl')),
      p.normalize(
        p.join(
          execDir,
          'data',
          'flutter_assets',
          'assets',
          'data',
          'slavery_archives_enriched.rl',
        ),
      ),
      p.normalize(
        p.join(
          execDir,
          '..',
          'Frameworks',
          'App.framework',
          'Resources',
          'flutter_assets',
          'assets',
          'data',
          'slavery_archives_enriched.rl',
        ),
      ),
      p.normalize(
        p.join(Directory.current.path, 'data', 'slavery_archives.rl'),
      ),
      p.normalize(
        p.join(Directory.current.path, '..', 'data', 'slavery_archives.rl'),
      ),
      p.normalize(p.join(execDir, 'data', 'slavery_archives.rl')),
      p.normalize(
        p.join(
          execDir,
          'data',
          'flutter_assets',
          'assets',
          'data',
          'slavery_archives.rl',
        ),
      ),
      p.normalize(
        p.join(
          execDir,
          '..',
          'Frameworks',
          'App.framework',
          'Resources',
          'flutter_assets',
          'assets',
          'data',
          'slavery_archives.rl',
        ),
      ),
    ];

    for (final candidate in directCandidates) {
      if (await File(candidate).exists()) {
        return candidate;
      }
    }

    // Standalone fallback: extract from Flutter assets into desktop Application Support directory
    final supportDir = await getApplicationSupportDirectory();
    await supportDir.create(recursive: true);
    final enrichedAsset = await _loadDatabaseAsset();
    final dbFile = File(p.join(supportDir.path, enrichedAsset.$1));
    final byteData = enrichedAsset.$2;
    final assetLen = byteData.lengthInBytes;

    if (!await dbFile.exists() || await dbFile.length() != assetLen) {
      debugPrint('Extracting Relate (.rl) desktop bundle ($assetLen bytes)...');
      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        assetLen,
      );
      await dbFile.writeAsBytes(bytes, flush: true);
    }
    return dbFile.path;
  }

  Future<(String, ByteData)> _loadDatabaseAsset() async {
    try {
      return (
        'slavery_archives_enriched.rl',
        await rootBundle.load('assets/data/slavery_archives_enriched.rl'),
      );
    } on FlutterError {
      return (
        'slavery_archives.rl',
        await rootBundle.load('assets/data/slavery_archives.rl'),
      );
    }
  }

  Future<void> initialize({String? databasePath}) async {
    if (_initialized) return;

    // 1. Resolve persistent Relate (.rl) single-file database
    _attach(databasePath ?? await _resolveDatabasePath());
    debugPrint(
      'Relate (.rl) initialized 100% in-process on Desktop via FFI (0 HTTP): $_resolvedDbPath',
    );
  }

  /// Loads the native library, binds its symbols and opens [dbPath]. Opening is
  /// a no-op in Go when the store is already open in this process, which makes
  /// this cheap to repeat from a worker isolate.
  void _attach(String dbPath) {
    if (_initialized) return;
    _resolvedDbPath = dbPath;

    // 2. Load compiled Go+RelateFFI native desktop shared library (.dylib / .so / .dll)
    _lib = _loadNativeLibrary();
    if (_lib == null) {
      throw StateError(
        'Failed to load native Go+RelateFFI desktop library. '
        'Run `make build-macos`, `make build-linux`, or `make build-windows` first.',
      );
    }

    _initDB = _lib!
        .lookup<NativeFunction<InitEmbeddedDBC>>('InitEmbeddedDB')
        .asFunction<InitEmbeddedDBDart>();
    _initAgentModel = _lib!
        .lookup<NativeFunction<InitAgentModelC>>('InitializeAgentFFI')
        .asFunction<InitAgentModelDart>();
    _askAgent = _lib!
        .lookup<NativeFunction<QueryJSONC>>('AskAgentFFI')
        .asFunction<QueryJSONDart>();
    _queryVoyages = _lib!
        .lookup<NativeFunction<QueryJSONC>>('QueryVoyagesFFI')
        .asFunction<QueryJSONDart>();
    _queryPersons = _lib!
        .lookup<NativeFunction<QueryJSONC>>('QueryPersonsFFI')
        .asFunction<QueryJSONDart>();
    _getRouteFlows = _lib!
        .lookup<NativeFunction<RouteFlowsC>>('GetRouteFlowsFFI')
        .asFunction<RouteFlowsDart>();
    _getTimelineMetrics = _lib!
        .lookup<NativeFunction<NoArgJSONC>>('GetTimelineMetricsFFI')
        .asFunction<NoArgJSONDart>();
    _executeGraphRAG = _lib!
        .lookup<NativeFunction<QueryJSONC>>('ExecuteGraphRAGFFI')
        .asFunction<QueryJSONDart>();
    _semanticSearch = _lib!
        .lookup<NativeFunction<QueryJSONC>>('SemanticSearchFFI')
        .asFunction<QueryJSONDart>();
    _verifyClaim = _lib!
        .lookup<NativeFunction<QueryJSONC>>('VerifyClaimFFI')
        .asFunction<QueryJSONDart>();
    _retrieveAgentContext = _lib!
        .lookup<NativeFunction<QueryJSONC>>('RetrieveAgentContextFFI')
        .asFunction<QueryJSONDart>();
    _executeCypher = _lib!
        .lookup<NativeFunction<QueryJSONC>>('ExecuteCypherFFI')
        .asFunction<QueryJSONDart>();
    _shortestPath = _lib!
        .lookup<NativeFunction<QueryJSONC>>('ShortestPathFFI')
        .asFunction<QueryJSONDart>();
    _expandGraph = _lib!
        .lookup<NativeFunction<QueryJSONC>>('ExpandGraphFFI')
        .asFunction<QueryJSONDart>();
    _searchGraph = _lib!
        .lookup<NativeFunction<SearchGraphC>>('SearchGraphFFI')
        .asFunction<SearchGraphDart>();
    _getStats = _lib!
        .lookup<NativeFunction<NoArgJSONC>>('GetStatsFFI')
        .asFunction<NoArgJSONDart>();
    _getArchiveMapData = _lib!
        .lookup<NativeFunction<NoArgJSONC>>('GetArchiveMapDataFFI')
        .asFunction<NoArgJSONDart>();
    _freeCString = _lib!
        .lookup<NativeFunction<FreeCStringC>>('FreeCString')
        .asFunction<FreeCStringDart>();

    // 3. Open `slavery_archives.rl` in read-only mode via Relate C-ABI v2
    final cPath = _resolvedDbPath.toNativeUtf8();
    final res = _initDB!(cPath);
    malloc.free(cPath);

    if (res != 0) {
      throw StateError('Relate OpenReadOnly failed via Go FFI (code: $res)');
    }

    _initialized = true;
  }

  /// Runs [call] on a background isolate and returns its decoded JSON, so that
  /// slow queries and model inference never block the UI.
  Future<Object?> invoke(
    EngineCall call, [
    List<Object?> args = const [],
  ]) async {
    if (!_initialized) {
      throw StateError('Go Relate FFI engine is not initialized');
    }
    return compute(_invokeOnWorker, (_resolvedDbPath, call, args));
  }

  /// Synchronous dispatch of [call] on the current isolate; returns raw JSON.
  String invokeDirect(EngineCall call, List<Object?> args) {
    switch (call) {
      case EngineCall.queryVoyages:
        return queryVoyagesDirect(args[0] as Map<String, dynamic>);
      case EngineCall.queryPersons:
        return queryPersonsDirect(args[0] as Map<String, dynamic>);
      case EngineCall.routeFlows:
        return getRouteFlowsDirect(
          yearMin: args[0] as int,
          yearMax: args[1] as int,
        );
      case EngineCall.timelineMetrics:
        return getTimelineMetricsDirect();
      case EngineCall.graphRag:
        return executeGraphRAGDirect(args[0] as Map<String, dynamic>);
      case EngineCall.semanticSearch:
        return semanticSearchDirect(args[0] as Map<String, dynamic>);
      case EngineCall.verifyClaim:
        return verifyClaimDirect(args[0] as String);
      case EngineCall.retrieveAgentContext:
        return retrieveAgentContextDirect(args[0] as String);
      case EngineCall.askAgent:
        return askAgentDirect(args[0] as String);
      case EngineCall.initializeAgent:
        return initializeLocalAgentDirect(args[0] as String, args[1] as String);
      case EngineCall.executeCypher:
        return executeCypherDirect(args[0] as String);
      case EngineCall.shortestPath:
        return shortestPathDirect(args[0] as String, args[1] as String);
      case EngineCall.expandGraph:
        return expandGraphDirect(args[0] as String);
      case EngineCall.searchGraph:
        return searchGraphDirect(args[0] as String, limit: args[1] as int);
      case EngineCall.stats:
        return getStatsDirect();
      case EngineCall.archiveMapData:
        return getArchiveMapDataDirect();
    }
  }

  DynamicLibrary? _loadNativeLibrary() {
    final execDir = File(Platform.resolvedExecutable).parent.path;
    final String name;
    final List<String> bundled;
    if (Platform.isMacOS) {
      name = 'librelateverify.dylib';
      bundled = [
        p.join(execDir, '..', 'Frameworks', name),
        p.join(execDir, name),
      ];
    } else if (Platform.isLinux) {
      name = 'librelateverify.so';
      bundled = [p.join(execDir, 'lib', name), p.join(execDir, name)];
    } else if (Platform.isWindows) {
      name = 'relateverify.dll';
      bundled = [p.join(execDir, name), p.join(execDir, 'librelateverify.dll')];
    } else {
      return null;
    }

    final candidates = <String>[
      ...bundled.map(p.normalize),
      // Development builds: the library is produced in `<repo>/bin` by
      // `make build-*`, above the working directory or the build output.
      ..._ancestorBinCandidates(Directory.current.path, name),
      ..._ancestorBinCandidates(execDir, name),
    ];
    for (final path in candidates) {
      if (File(path).existsSync()) {
        return DynamicLibrary.open(path);
      }
    }
    // Last resort: let the system loader search its default paths.
    return DynamicLibrary.open(name);
  }

  /// `bin/<name>` in [start] and each of its parent directories.
  Iterable<String> _ancestorBinCandidates(String start, String name) sync* {
    var dir = p.normalize(p.absolute(start));
    for (var depth = 0; depth < 12; depth++) {
      yield p.join(dir, 'bin', name);
      final parent = p.dirname(dir);
      if (parent == dir) break;
      dir = parent;
    }
  }

  String _consumeCString(Pointer<Utf8> cOut) {
    if (cOut == nullptr) {
      throw StateError('Null C-string returned by Go Relate FFI');
    }
    final res = cOut.toDartString();
    _freeCString!(cOut);
    return res;
  }

  String _callWithString(QueryJSONDart? fn, String arg) {
    if (fn == null || _freeCString == null) {
      throw StateError('Go Relate FFI engine is not initialized');
    }
    final cIn = arg.toNativeUtf8();
    try {
      return _consumeCString(fn(cIn));
    } finally {
      malloc.free(cIn);
    }
  }

  String queryVoyagesDirect(Map<String, dynamic> filter) =>
      _callWithString(_queryVoyages, jsonEncode(filter));

  String queryPersonsDirect(Map<String, dynamic> filter) =>
      _callWithString(_queryPersons, jsonEncode(filter));

  String _callNoArg(NoArgJSONDart? fn) {
    if (fn == null || _freeCString == null) {
      throw StateError('Go Relate FFI engine is not initialized');
    }
    return _consumeCString(fn());
  }

  String getRouteFlowsDirect({int yearMin = 1500, int yearMax = 1867}) {
    final fn = _getRouteFlows;
    if (fn == null || _freeCString == null) {
      throw StateError('Go Relate FFI engine is not initialized');
    }
    return _consumeCString(fn(yearMin, yearMax));
  }

  String getTimelineMetricsDirect() => _callNoArg(_getTimelineMetrics);

  String executeGraphRAGDirect(Map<String, dynamic> req) =>
      _callWithString(_executeGraphRAG, jsonEncode(req));

  String semanticSearchDirect(Map<String, dynamic> req) =>
      _callWithString(_semanticSearch, jsonEncode(req));

  String verifyClaimDirect(String claim) =>
      _callWithString(_verifyClaim, claim);

  String retrieveAgentContextDirect(String question) =>
      _callWithString(_retrieveAgentContext, question);

  String initializeLocalAgentDirect(String modelPath, String libraryPath) {
    if (_initAgentModel == null || _freeCString == null) {
      throw StateError('The embedded Go archive engine is not initialized');
    }
    final model = modelPath.toNativeUtf8();
    final library = libraryPath.toNativeUtf8();
    try {
      return _consumeCString(_initAgentModel!(model, library));
    } finally {
      malloc.free(model);
      malloc.free(library);
    }
  }

  String askAgentDirect(String question) =>
      _callWithString(_askAgent, question);

  String executeCypherDirect(String cypher) =>
      _callWithString(_executeCypher, cypher);

  String shortestPathDirect(String from, String to) =>
      _callWithString(_shortestPath, jsonEncode({'from': from, 'to': to}));

  String expandGraphDirect(String nodeId) =>
      _callWithString(_expandGraph, nodeId);

  String searchGraphDirect(String query, {int limit = 20}) {
    final fn = _searchGraph;
    if (fn == null || _freeCString == null) {
      throw StateError('Go Relate FFI engine is not initialized');
    }
    final cQuery = query.toNativeUtf8();
    try {
      return _consumeCString(fn(cQuery, limit));
    } finally {
      malloc.free(cQuery);
    }
  }

  String getStatsDirect() => _callNoArg(_getStats);
  String getArchiveMapDataDirect() => _callNoArg(_getArchiveMapData);
}
