import '../../core/ffi/go_engine.dart';
import '../models/archive_map.dart';
import '../models/graphrag.dart';
import '../models/person.dart';
import '../models/route_flow.dart';
import '../models/voyage.dart';

/// 100% In-Memory Dart FFI Data Service (`Dart -> Go -> RelateFFI -> slavery_archives.rl`).
/// Zero HTTP server, zero network socket. Every call runs on a background
/// isolate, so the UI stays responsive while Relate executes the query.
class ApiService {
  final GoEmbeddedEngine _engine = GoEmbeddedEngine.instance;

  Never _fail(Object? error) => throw Exception('Relate FFI error: $error');

  Future<Map<String, dynamic>> _object(
    EngineCall call, [
    List<Object?> args = const [],
  ]) async {
    final decoded = await _engine.invoke(call, args);
    if (decoded is! Map<String, dynamic>) {
      _fail('unexpected ${decoded.runtimeType} payload');
    }
    if (decoded.containsKey('error')) _fail(decoded['error']);
    return decoded;
  }

  Future<List<dynamic>> _list(
    EngineCall call, [
    List<Object?> args = const [],
  ]) async {
    final decoded = await _engine.invoke(call, args);
    if (decoded is Map<String, dynamic> && decoded.containsKey('error')) {
      _fail(decoded['error']);
    }
    // A nil Go slice is encoded as JSON null.
    if (decoded == null) return const [];
    if (decoded is! List<dynamic>) {
      _fail('unexpected ${decoded.runtimeType} payload');
    }
    return decoded;
  }

  Future<VoyageListResult> getVoyages({
    String search = '',
    String vessel = '',
    String captain = '',
    String flag = '',
    String embarkPort = '',
    String disembarkPort = '',
    int yearMin = 1500,
    int yearMax = 1867,
    int limit = 50,
    int offset = 0,
  }) async {
    final filter = <String, dynamic>{
      'search': search,
      'vessel': vessel,
      'captain': captain,
      'flag': flag,
      'embark_port': embarkPort,
      'disembark_port': disembarkPort,
      'year_min': yearMin,
      'year_max': yearMax,
      'limit': limit,
      'offset': offset,
    };
    return VoyageListResult.fromJson(
      await _object(EngineCall.queryVoyages, [filter]),
    );
  }

  Future<PersonListResult> getPersons({
    String search = '',
    String role = '',
    String ethnonym = '',
    String gender = '',
    int limit = 50,
    int offset = 0,
  }) async {
    final filter = <String, dynamic>{
      'search': search,
      'role': role,
      'ethnonym': ethnonym,
      'gender': gender,
      'limit': limit,
      'offset': offset,
    };
    return PersonListResult.fromJson(
      await _object(EngineCall.queryPersons, [filter]),
    );
  }

  Future<List<RouteFlow>> getRouteFlows({
    int yearMin = 1500,
    int yearMax = 1867,
  }) async {
    final rows = await _list(EngineCall.routeFlows, [yearMin, yearMax]);
    return rows
        .map((e) => RouteFlow.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<ArchiveMapData> getArchiveMapData() async {
    return ArchiveMapData.fromJson(await _object(EngineCall.archiveMapData));
  }

  Future<List<Map<String, dynamic>>> getTimelineMetrics() async {
    final rows = await _list(EngineCall.timelineMetrics);
    return rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<GraphRAGResponse> executeGraphRAG(String question) async {
    final req = <String, dynamic>{'question': question, 'max_hops': 2};
    return GraphRAGResponse.fromJson(await _object(EngineCall.graphRag, [req]));
  }

  Future<SemanticSearchResponse> semanticSearch(
    String query, {
    String entityType = 'ALL',
    int limit = 20,
  }) async {
    final req = <String, dynamic>{
      'query': query,
      'entity_type': entityType,
      'limit': limit,
    };
    return SemanticSearchResponse.fromJson(
      await _object(EngineCall.semanticSearch, [req]),
    );
  }

  Future<VerdictResponse> verifyClaimSync(String claim) async {
    return VerdictResponse.fromJson(
      await _object(EngineCall.verifyClaim, [claim]),
    );
  }

  Future<Map<String, dynamic>> retrieveAgentContext(String question) =>
      _object(EngineCall.retrieveAgentContext, [question]);

  Future<Map<String, dynamic>> executeCypher(String cypher) =>
      _object(EngineCall.executeCypher, [cypher]);

  Future<Map<String, dynamic>> findShortestPath(String from, String to) =>
      _object(EngineCall.shortestPath, [from, to]);

  Future<GraphNeighborhood> expandGraph(String nodeId) async {
    return GraphNeighborhood.fromJson(
      await _object(EngineCall.expandGraph, [nodeId]),
    );
  }

  Future<GraphNeighborhood> searchGraph(String query, {int limit = 20}) async {
    return GraphNeighborhood.fromJson(
      await _object(EngineCall.searchGraph, [query, limit]),
    );
  }

  Future<Map<String, dynamic>> getStats() => _object(EngineCall.stats);
}
