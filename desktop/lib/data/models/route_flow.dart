class RouteFlow {
  final String fromPort;
  final String fromCountry;
  final double fromLat;
  final double fromLon;
  final String toPort;
  final String toCountry;
  final double toLat;
  final double toLon;
  final int voyagesCount;
  final int totalEmbarked;
  final int totalDisembarked;
  final double avgMortality;

  RouteFlow({
    required this.fromPort,
    required this.fromCountry,
    required this.fromLat,
    required this.fromLon,
    required this.toPort,
    required this.toCountry,
    required this.toLat,
    required this.toLon,
    required this.voyagesCount,
    required this.totalEmbarked,
    required this.totalDisembarked,
    required this.avgMortality,
  });

  factory RouteFlow.fromJson(Map<String, dynamic> json) {
    return RouteFlow(
      fromPort: json['from_port'] ?? '',
      fromCountry: json['from_country'] ?? '',
      fromLat: (json['from_lat'] as num?)?.toDouble() ?? 0.0,
      fromLon: (json['from_lon'] as num?)?.toDouble() ?? 0.0,
      toPort: json['to_port'] ?? '',
      toCountry: json['to_country'] ?? '',
      toLat: (json['to_lat'] as num?)?.toDouble() ?? 0.0,
      toLon: (json['to_lon'] as num?)?.toDouble() ?? 0.0,
      voyagesCount: json['voyages_count'] ?? 0,
      totalEmbarked: json['total_embarked'] ?? 0,
      totalDisembarked: json['total_disembarked'] ?? 0,
      avgMortality: (json['avg_mortality'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() => {
    'from_port': fromPort,
    'from_country': fromCountry,
    'from_lat': fromLat,
    'from_lon': fromLon,
    'to_port': toPort,
    'to_country': toCountry,
    'to_lat': toLat,
    'to_lon': toLon,
    'voyages_count': voyagesCount,
    'total_embarked': totalEmbarked,
    'total_disembarked': totalDisembarked,
    'avg_mortality': avgMortality,
  };
}
