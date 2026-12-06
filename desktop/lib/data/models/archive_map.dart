class ArchiveMapPlace {
  final String id;
  final String name;
  final String dataset;
  final String sourceField;
  final String coordinateBasis;
  final double? latitude;
  final double? longitude;
  final int voyageCount;
  final int personCount;
  final int vesselMentions;
  final int yearMin;
  final int yearMax;
  final List<String> voyageExamples;
  final List<String> personExamples;
  final List<String> vesselExamples;

  const ArchiveMapPlace({
    required this.id,
    required this.name,
    required this.dataset,
    required this.sourceField,
    required this.coordinateBasis,
    required this.latitude,
    required this.longitude,
    required this.voyageCount,
    required this.personCount,
    required this.vesselMentions,
    required this.yearMin,
    required this.yearMax,
    required this.voyageExamples,
    required this.personExamples,
    required this.vesselExamples,
  });

  bool get hasCoordinates => latitude != null && longitude != null;

  factory ArchiveMapPlace.fromJson(Map<String, dynamic> json) {
    List<String> strings(String key) => (json[key] as List<dynamic>? ?? [])
        .map((value) => value.toString())
        .where((value) => value.isNotEmpty)
        .toList();
    return ArchiveMapPlace(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      dataset: json['dataset']?.toString() ?? '',
      sourceField: json['source_field']?.toString() ?? '',
      coordinateBasis: json['coordinate_basis']?.toString() ?? '',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      voyageCount: (json['voyage_count'] as num?)?.toInt() ?? 0,
      personCount: (json['person_count'] as num?)?.toInt() ?? 0,
      vesselMentions: (json['vessel_mentions'] as num?)?.toInt() ?? 0,
      yearMin: (json['year_min'] as num?)?.toInt() ?? 0,
      yearMax: (json['year_max'] as num?)?.toInt() ?? 0,
      voyageExamples: strings('voyage_examples'),
      personExamples: strings('person_examples'),
      vesselExamples: strings('vessel_examples'),
    );
  }
}

class ArchiveMapRoute {
  final String id;
  final String dataset;
  final int year;
  final String originId;
  final String origin;
  final double originLat;
  final double originLon;
  final String destinationId;
  final String destination;
  final double destinationLat;
  final double destinationLon;
  final int voyageCount;
  final int embarked;
  final int disembarked;
  final bool hasImputedEndpoint;
  final List<String> vesselExamples;

  const ArchiveMapRoute({
    required this.id,
    required this.dataset,
    required this.year,
    required this.originId,
    required this.origin,
    required this.originLat,
    required this.originLon,
    required this.destinationId,
    required this.destination,
    required this.destinationLat,
    required this.destinationLon,
    required this.voyageCount,
    required this.embarked,
    required this.disembarked,
    required this.hasImputedEndpoint,
    required this.vesselExamples,
  });

  factory ArchiveMapRoute.fromJson(Map<String, dynamic> json) =>
      ArchiveMapRoute(
        id: json['id']?.toString() ?? '',
        dataset: json['dataset']?.toString() ?? '',
        year: (json['year'] as num?)?.toInt() ?? 0,
        originId: json['origin_id']?.toString() ?? '',
        origin: json['origin']?.toString() ?? '',
        originLat: (json['origin_lat'] as num?)?.toDouble() ?? 0,
        originLon: (json['origin_lon'] as num?)?.toDouble() ?? 0,
        destinationId: json['destination_id']?.toString() ?? '',
        destination: json['destination']?.toString() ?? '',
        destinationLat: (json['destination_lat'] as num?)?.toDouble() ?? 0,
        destinationLon: (json['destination_lon'] as num?)?.toDouble() ?? 0,
        voyageCount: (json['voyage_count'] as num?)?.toInt() ?? 0,
        embarked: (json['embarked'] as num?)?.toInt() ?? 0,
        disembarked: (json['disembarked'] as num?)?.toInt() ?? 0,
        hasImputedEndpoint: json['has_imputed_endpoint'] == true,
        vesselExamples: (json['vessel_examples'] as List<dynamic>? ?? [])
            .map((value) => value.toString())
            .where((value) => value.isNotEmpty)
            .toList(),
      );
}

class ArchiveMapData {
  final List<ArchiveMapPlace> places;
  final List<ArchiveMapRoute> routes;

  const ArchiveMapData({required this.places, required this.routes});

  factory ArchiveMapData.fromJson(Map<String, dynamic> json) => ArchiveMapData(
    places: (json['places'] as List<dynamic>? ?? [])
        .map((item) => ArchiveMapPlace.fromJson(item as Map<String, dynamic>))
        .toList(),
    routes: (json['routes'] as List<dynamic>? ?? [])
        .map((item) => ArchiveMapRoute.fromJson(item as Map<String, dynamic>))
        .toList(),
  );
}
