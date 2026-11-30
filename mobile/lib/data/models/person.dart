class Person {
  final String id;
  final String canonicalName;
  final String africanName;
  final String originEthnonym;
  final String role;
  final String gender;
  final int age;
  final double heightCm;
  final String arrivalPlace;
  final int arrivalYear;

  Person({
    required this.id,
    required this.canonicalName,
    required this.africanName,
    required this.originEthnonym,
    required this.role,
    required this.gender,
    required this.age,
    required this.heightCm,
    required this.arrivalPlace,
    required this.arrivalYear,
  });

  factory Person.fromJson(Map<String, dynamic> json) {
    return Person(
      id: json['id'] ?? '',
      canonicalName: json['canonical_name'] ?? '',
      africanName: json['african_name'] ?? '',
      originEthnonym: json['origin_ethnonym'] ?? '',
      role: json['role'] ?? '',
      gender: json['gender'] ?? '',
      age: json['age'] ?? 0,
      heightCm: (json['height_cm'] as num?)?.toDouble() ?? 0.0,
      arrivalPlace: json['arrival_place'] ?? '',
      arrivalYear: json['arrival_year'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'canonical_name': canonicalName,
    'african_name': africanName,
    'origin_ethnonym': originEthnonym,
    'role': role,
    'gender': gender,
    'age': age,
    'height_cm': heightCm,
    'arrival_place': arrivalPlace,
    'arrival_year': arrivalYear,
  };
}

class PersonListResult {
  final List<Person> persons;
  final int total;
  final int limit;
  final int offset;

  PersonListResult({
    required this.persons,
    required this.total,
    required this.limit,
    required this.offset,
  });

  factory PersonListResult.fromJson(Map<String, dynamic> json) {
    final list = (json['persons'] as List<dynamic>?)
            ?.map((e) => Person.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    return PersonListResult(
      persons: list,
      total: json['total'] ?? 0,
      limit: json['limit'] ?? 50,
      offset: json['offset'] ?? 0,
    );
  }
}
