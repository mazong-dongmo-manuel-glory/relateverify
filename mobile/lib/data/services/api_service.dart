import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../core/ffi/go_engine.dart';
import '../models/graphrag.dart';
import '../models/person.dart';
import '../models/route_flow.dart';
import '../models/voyage.dart';

class ApiService {
  final GoEmbeddedEngine _engine = GoEmbeddedEngine.instance;

  String get _baseUrl => _engine.baseUrl;

  /// Récupère la liste filtrée des voyages (FFI in-memory prioritaire, HTTP fallback)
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
    final filter = {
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

    // 1. Essai FFI direct ultra-rapide
    final ffiRes = _engine.queryVoyagesDirect(filter);
    if (ffiRes != null && ffiRes.isNotEmpty && !ffiRes.contains('"error"')) {
      try {
        final decoded = jsonDecode(ffiRes) as Map<String, dynamic>;
        return VoyageListResult.fromJson(decoded);
      } catch (e) {
        debugPrint('Erreur décodage JSON FFI: $e');
      }
    }

    // 2. Fallback HTTP sur le serveur Go embarqué
    final queryParams = <String, String>{
      'search': search,
      'vessel': vessel,
      'captain': captain,
      'flag': flag,
      'embark_port': embarkPort,
      'disembark_port': disembarkPort,
      'year_min': yearMin.toString(),
      'year_max': yearMax.toString(),
      'limit': limit.toString(),
      'offset': offset.toString(),
    };

    final uri = Uri.parse('$_baseUrl/api/voyages').replace(queryParameters: queryParams);
    final response = await http.get(uri);
    if (response.statusCode == 200) {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      return VoyageListResult.fromJson(decoded);
    } else {
      throw Exception('Erreur HTTP ${response.statusCode}: ${response.body}');
    }
  }

  /// Récupère la liste des personnes & biographies
  Future<PersonListResult> getPersons({
    String search = '',
    String role = '',
    String ethnonym = '',
    String gender = '',
    int limit = 50,
    int offset = 0,
  }) async {
    final filter = {
      'search': search,
      'role': role,
      'ethnonym': ethnonym,
      'gender': gender,
      'limit': limit,
      'offset': offset,
    };

    final ffiRes = _engine.queryPersonsDirect(filter);
    if (ffiRes != null && ffiRes.isNotEmpty && !ffiRes.contains('"error"')) {
      try {
        final decoded = jsonDecode(ffiRes) as Map<String, dynamic>;
        return PersonListResult.fromJson(decoded);
      } catch (e) {
        debugPrint('Erreur décodage JSON FFI persons: $e');
      }
    }

    final queryParams = <String, String>{
      'search': search,
      'role': role,
      'ethnonym': ethnonym,
      'gender': gender,
      'limit': limit.toString(),
      'offset': offset.toString(),
    };
    final uri = Uri.parse('$_baseUrl/api/persons').replace(queryParameters: queryParams);
    final response = await http.get(uri);
    if (response.statusCode == 200) {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      return PersonListResult.fromJson(decoded);
    } else {
      throw Exception('Erreur HTTP ${response.statusCode}: ${response.body}');
    }
  }

  /// Récupère les flux géospatiaux
  Future<List<RouteFlow>> getRouteFlows({int yearMin = 1500, int yearMax = 1867}) async {
    final uri = Uri.parse('$_baseUrl/api/routes?year_min=$yearMin&year_max=$yearMax');
    final response = await http.get(uri);
    if (response.statusCode == 200) {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
      return decoded.map((e) => RouteFlow.fromJson(e as Map<String, dynamic>)).toList();
    } else {
      throw Exception('Erreur HTTP ${response.statusCode}: ${response.body}');
    }
  }

  /// Exécute une interrogation GraphRAG
  Future<GraphRAGResponse> executeGraphRAG(String question) async {
    final req = {'question': question, 'max_hops': 2, 'model': 'gemma-4-e4b'};

    final ffiRes = _engine.executeGraphRAGDirect(req);
    if (ffiRes != null && ffiRes.isNotEmpty && !ffiRes.contains('"error"')) {
      try {
        final decoded = jsonDecode(ffiRes) as Map<String, dynamic>;
        return GraphRAGResponse.fromJson(decoded);
      } catch (e) {
        debugPrint('Erreur décodage JSON FFI graphrag: $e');
      }
    }

    final uri = Uri.parse('$_baseUrl/api/graphrag');
    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(req),
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      return GraphRAGResponse.fromJson(decoded);
    } else {
      throw Exception('Erreur HTTP ${response.statusCode}: ${response.body}');
    }
  }

  /// Audite une assertion historique (mode synchrone)
  Future<VerdictResponse> verifyClaimSync(String claim) async {
    final uri = Uri.parse('$_baseUrl/api/verify');
    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'claim': claim}),
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      return VerdictResponse.fromJson(decoded);
    } else {
      throw Exception('Erreur audit HTTP ${response.statusCode}: ${response.body}');
    }
  }

  /// Déploie le voisinage d'un nœud dans le graphe
  Future<GraphNeighborhood> expandGraph(String nodeId) async {
    final uri = Uri.parse('$_baseUrl/api/graph/expand/$nodeId');
    final response = await http.get(uri);
    if (response.statusCode == 200) {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      return GraphNeighborhood.fromJson(decoded);
    } else {
      throw Exception('Erreur HTTP ${response.statusCode}: ${response.body}');
    }
  }
}
