class GraphRAGRequest {
  final String question;
  final int maxHops;
  final String model;

  GraphRAGRequest({
    required this.question,
    this.maxHops = 2,
    this.model = 'local-lmf3',
  });

  Map<String, dynamic> toJson() => {
    'question': question,
    'max_hops': maxHops,
    'model': model,
  };
}

class GraphRAGPath {
  final String source;
  final String relation;
  final String target;
  final String explanation;

  GraphRAGPath({
    required this.source,
    required this.relation,
    required this.target,
    required this.explanation,
  });

  factory GraphRAGPath.fromJson(Map<String, dynamic> json) {
    return GraphRAGPath(
      source: json['source'] ?? '',
      relation: json['relation'] ?? '',
      target: json['target'] ?? '',
      explanation: json['explanation'] ?? '',
    );
  }
}

class GraphNode {
  final String id;
  final String label;
  final String name;
  final String color;
  final Map<String, dynamic> details;

  GraphNode({
    required this.id,
    required this.label,
    required this.name,
    required this.color,
    required this.details,
  });

  factory GraphNode.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>? ?? {};
    return GraphNode(
      id: data['id'] ?? '',
      label: data['label'] ?? '',
      name: data['name'] ?? data['id'] ?? '',
      color: data['color'] ?? '#3B82F6',
      details: data['details'] as Map<String, dynamic>? ?? {},
    );
  }
}

class GraphEdge {
  final String id;
  final String source;
  final String target;
  final String label;

  GraphEdge({
    required this.id,
    required this.source,
    required this.target,
    required this.label,
  });

  factory GraphEdge.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>? ?? {};
    return GraphEdge(
      id: data['id'] ?? '',
      source: data['source'] ?? '',
      target: data['target'] ?? '',
      label: data['label'] ?? '',
    );
  }
}

class GraphNeighborhood {
  final List<GraphNode> nodes;
  final List<GraphEdge> edges;

  GraphNeighborhood({required this.nodes, required this.edges});

  factory GraphNeighborhood.fromJson(Map<String, dynamic> json) {
    final nList = (json['nodes'] as List<dynamic>?)
            ?.map((e) => GraphNode.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    final eList = (json['edges'] as List<dynamic>?)
            ?.map((e) => GraphEdge.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    return GraphNeighborhood(nodes: nList, edges: eList);
  }
}

class GraphRAGResponse {
  final String question;
  final String answer;
  final String confidence;
  final String perspective;
  final List<GraphRAGPath> reasoningPaths;
  final List<String> citations;
  final GraphNeighborhood? subgraph;
  final int executionMs;

  GraphRAGResponse({
    required this.question,
    required this.answer,
    required this.confidence,
    required this.perspective,
    required this.reasoningPaths,
    required this.citations,
    this.subgraph,
    required this.executionMs,
  });

  factory GraphRAGResponse.fromJson(Map<String, dynamic> json) {
    final pList = (json['reasoning_paths'] as List<dynamic>?)
            ?.map((e) => GraphRAGPath.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    final cList = (json['citations'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];

    GraphNeighborhood? sub;
    if (json['subgraph'] != null) {
      sub = GraphNeighborhood.fromJson(json['subgraph'] as Map<String, dynamic>);
    }

    return GraphRAGResponse(
      question: json['question'] ?? '',
      answer: json['answer'] ?? '',
      confidence: json['confidence'] ?? 'MEDIUM',
      // The Go engine names this field `perspective_analysis`.
      perspective: json['perspective_analysis'] ?? json['perspective'] ?? '',
      reasoningPaths: pList,
      citations: cList,
      subgraph: sub,
      executionMs: json['execution_ms'] ?? 0,
    );
  }
}

class DiffEntry {
  final String dimension;
  final String claimedValue;
  final String archivalValue;
  final String status;
  final String citationId;

  DiffEntry({
    required this.dimension,
    required this.claimedValue,
    required this.archivalValue,
    required this.status,
    required this.citationId,
  });

  factory DiffEntry.fromJson(Map<String, dynamic> json) {
    return DiffEntry(
      dimension: json['dimension'] ?? '',
      claimedValue: json['claimed_value'] ?? '',
      archivalValue: json['archival_value'] ?? '',
      status: json['status'] ?? 'MISSING',
      citationId: json['citation_id'] ?? '',
    );
  }
}

class VerdictResponse {
  final String claim;
  final String verdict;
  final String summary;
  final String archivalCaveat;
  final List<DiffEntry> diffTable;
  final List<String> citations;
  final List<String> cypherQueries;
  final List<String> graphPaths;
  final String slavevoyagesUrl;
  final int executionMs;

  VerdictResponse({
    required this.claim,
    required this.verdict,
    required this.summary,
    required this.archivalCaveat,
    required this.diffTable,
    required this.citations,
    this.cypherQueries = const [],
    this.graphPaths = const [],
    this.slavevoyagesUrl = '',
    required this.executionMs,
  });

  factory VerdictResponse.fromJson(Map<String, dynamic> json) {
    final dList = (json['diff_table'] as List<dynamic>?)
            ?.map((e) => DiffEntry.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    final cList = (json['citations'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];
    final qList = (json['cypher_queries'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];
    final pList = (json['graph_paths'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];

    return VerdictResponse(
      claim: json['claim'] ?? '',
      verdict: json['verdict'] ?? 'UNVERIFIED',
      summary: json['summary'] ?? '',
      archivalCaveat: json['archival_caveat'] ?? '',
      diffTable: dList,
      citations: cList,
      cypherQueries: qList,
      graphPaths: pList,
      slavevoyagesUrl: json['slavevoyages_url'] ?? '',
      executionMs: json['execution_ms'] ?? 0,
    );
  }
}

class SemanticMatch {
  final String id;
  final String entityType;
  final String title;
  final String subtitle;
  final String snippet;
  final double score;
  final double vectorScore;
  final double lexicalScore;
  final List<String> matchedConcepts;
  final Map<String, dynamic> metadata;

  SemanticMatch({
    required this.id,
    required this.entityType,
    required this.title,
    required this.subtitle,
    required this.snippet,
    required this.score,
    required this.vectorScore,
    required this.lexicalScore,
    required this.matchedConcepts,
    required this.metadata,
  });

  factory SemanticMatch.fromJson(Map<String, dynamic> json) {
    return SemanticMatch(
      id: json['id'] ?? '',
      entityType: json['entity_type'] ?? '',
      title: json['title'] ?? '',
      subtitle: json['subtitle'] ?? '',
      snippet: json['snippet'] ?? '',
      score: (json['score'] as num?)?.toDouble() ?? 0.0,
      vectorScore: (json['vector_score'] as num?)?.toDouble() ?? 0.0,
      lexicalScore: (json['lexical_score'] as num?)?.toDouble() ?? 0.0,
      matchedConcepts: (json['matched_concepts'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      metadata: json['metadata'] as Map<String, dynamic>? ?? {},
    );
  }
}

class SemanticSearchResponse {
  final String query;
  final int vectorDim;
  final int indexedVectors;
  final List<String> matchedConcepts;
  final List<SemanticMatch> results;
  final int executionMs;

  SemanticSearchResponse({
    required this.query,
    required this.vectorDim,
    required this.indexedVectors,
    required this.matchedConcepts,
    required this.results,
    required this.executionMs,
  });

  factory SemanticSearchResponse.fromJson(Map<String, dynamic> json) {
    return SemanticSearchResponse(
      query: json['query'] ?? '',
      vectorDim: (json['vector_dim'] as num?)?.toInt() ?? 384,
      indexedVectors: (json['indexed_vectors'] as num?)?.toInt() ?? 0,
      matchedConcepts: (json['matched_concepts'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      results: (json['results'] as List<dynamic>?)
              ?.map((e) => SemanticMatch.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      executionMs: (json['execution_ms'] as num?)?.toInt() ?? 0,
    );
  }
}
