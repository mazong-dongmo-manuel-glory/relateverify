class Voyage {
  final String id;
  final int yearStart;
  final int yearEnd;
  final String vesselId;
  final String vesselName;
  final String captainName;
  final String nationalCarrier;
  final String embarkationPort;
  final String disembarkationPort;
  final int embarkedCount;
  final int disembarkedCount;
  final double mortalityRate;
  final int durationDays;
  final String outcome;

  Voyage({
    required this.id,
    required this.yearStart,
    required this.yearEnd,
    required this.vesselId,
    required this.vesselName,
    required this.captainName,
    required this.nationalCarrier,
    required this.embarkationPort,
    required this.disembarkationPort,
    required this.embarkedCount,
    required this.disembarkedCount,
    required this.mortalityRate,
    required this.durationDays,
    required this.outcome,
  });

  factory Voyage.fromJson(Map<String, dynamic> json) {
    return Voyage(
      id: json['id'] ?? '',
      yearStart: json['year_start'] ?? 0,
      yearEnd: json['year_end'] ?? 0,
      vesselId: json['vessel_id'] ?? '',
      vesselName: json['vessel_name'] ?? '',
      captainName: json['captain'] ?? json['captain_name'] ?? '',
      nationalCarrier: json['flag'] ?? json['national_carrier'] ?? '',
      embarkationPort: json['embark_port'] ?? json['embarkation_port'] ?? '',
      disembarkationPort: json['disembark_port'] ?? json['disembarkation_port'] ?? '',
      embarkedCount: json['embarked_count'] ?? 0,
      disembarkedCount: json['disembarked_count'] ?? 0,
      mortalityRate: (json['mortality_rate'] as num?)?.toDouble() ?? 0.0,
      durationDays: json['duration_days'] ?? 0,
      outcome: json['outcome'] ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'year_start': yearStart,
    'year_end': yearEnd,
    'vessel_id': vesselId,
    'vessel_name': vesselName,
    'captain_name': captainName,
    'national_carrier': nationalCarrier,
    'embarkation_port': embarkationPort,
    'disembarkation_port': disembarkationPort,
    'embarked_count': embarkedCount,
    'disembarked_count': disembarkedCount,
    'mortality_rate': mortalityRate,
    'duration_days': durationDays,
    'outcome': outcome,
  };
}

class VoyageListResult {
  final List<Voyage> voyages;
  final int total;
  final int limit;
  final int offset;

  VoyageListResult({
    required this.voyages,
    required this.total,
    required this.limit,
    required this.offset,
  });

  factory VoyageListResult.fromJson(Map<String, dynamic> json) {
    final list = (json['voyages'] as List<dynamic>?)
            ?.map((e) => Voyage.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    return VoyageListResult(
      voyages: list,
      total: json['total'] ?? 0,
      limit: json['limit'] ?? 50,
      offset: json['offset'] ?? 0,
    );
  }
}
