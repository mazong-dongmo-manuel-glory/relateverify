/// Public-facing names for historical values stored as codes or raw register strings.
class PublicLabels {
  static String vessel(String value) {
    final text = value.trim();
    if (text.isEmpty || text.toLowerCase() == 'unnamed vessel') {
      return 'Unnamed vessel';
    }
    if (text == '?') return 'Name not recorded';
    return text;
  }

  static String flag(String value) {
    final text = value.trim();
    if (text.isEmpty || text == '?') return 'Not recorded';
    const labels = {
      'portugal': 'Portugal',
      'brazil': 'Brazil',
      'france': 'France',
      'great britain': 'Great Britain',
      'britain': 'Great Britain',
      'england': 'England',
      'spain': 'Spain',
      'uruguay': 'Uruguay',
      'netherlands': 'Netherlands',
      'dutch': 'Netherlands',
      'u.s.a.': 'United States',
      'usa': 'United States',
      'united states': 'United States',
      'denmark': 'Denmark',
      'danish': 'Denmark',
    };
    return text
        .split('/')
        .map((part) => labels[part.trim().toLowerCase()] ?? part.trim())
        .join(' / ');
  }

  static String place(String value) {
    var text = value.trim();
    if (text.isEmpty || text == '?') return 'Unspecified location';
    final lower = text.toLowerCase();
    if (lower == 'africa., port unspecified') {
      return 'Africa, port unspecified';
    }
    if (lower == 'west central africa and st. helena, port unspecified') {
      return 'West Central Africa and St. Helena, port unspecified';
    }
    return text;
  }

  /// Role recorded for a person, captain, or vessel owner.
  static String role(String value) {
    switch (value.toLowerCase()) {
      case 'captain':
        return 'Captain';
      case 'owner':
        return 'Vessel owner';
      case 'liberated_african':
        return 'Liberated African (register record)';
      case 'abolitionist_author':
        return 'Abolitionist · published narrative';
      case 'survivor_narrator':
        return 'Survivor narrative';
      case 'rebel_leader':
        return 'Resistance leader';
      case '':
        return 'Documented individual';
      default:
        return value.replaceAll('_', ' ');
    }
  }

  /// Sex and age group as written in the registers.
  static String gender(String value) {
    switch (value.trim().toLowerCase()) {
      case 'male':
        return 'man';
      case 'female':
        return 'woman';
      case 'boy':
        return 'boy';
      case 'girl':
        return 'girl';
      default:
        return value.trim();
    }
  }

  /// Origin as recorded for a person. The registers of liberated Africans
  /// often give none; the database then carries the register's name instead.
  static String origin(String value) {
    final text = value.trim();
    if (text.isEmpty) return 'Not specified';
    if (text.toLowerCase() == 'liberated african register') {
      return 'Not specified in register';
    }
    return text;
  }

  static String entityType(String value) {
    switch (value.toLowerCase()) {
      case 'person':
      case 'captain':
      case 'owner':
        return 'Person';
      case 'vessel':
        return 'Vessel';
      case 'voyage':
        return 'Voyage';
      case 'place':
        return 'Place';
      case 'archivesource':
        return 'Archive source';
      case 'archive':
        return 'Archive';
      case 'documented_person':
        return 'Documented person';
      case 'vessel_name':
        return 'Recorded vessel name';
      case 'place_mention':
      case 'region_mention':
        return 'Recorded place';
      case 'source_citation':
        return 'Archive citation';
      case 'enslaver_attribution':
        return 'Historical attribution';
      case 'unresolved_voyage_reference':
        return 'Unresolved voyage reference';
      default:
        return value;
    }
  }

  static String relation(String value) {
    switch (value.toUpperCase()) {
      case 'TRAVELED_ON':
        return 'traveled aboard';
      case 'OPERATED_VOYAGE':
        return 'operated voyage';
      case 'COMMANDED':
        return 'commanded';
      case 'OWNED_VOYAGE':
        return 'owned voyage';
      case 'EMBARKED_AT':
        return 'embarked at';
      case 'DISEMBARKED_AT':
        return 'disembarked at';
      case 'DOCUMENTED_IN':
      case 'PERSON_DOCUMENTED_IN':
        return 'documented in';
      case 'RECORDED_IN_VOYAGE':
        return 'explicitly linked to voyage';
      case 'RECORDED_ON_NAMED_VESSEL':
        return 'recorded on vessel';
      case 'RECORDED_AT_PLACE':
        return 'recorded at place';
      case 'HAS_RECORDED_LABEL':
        return 'carries source label';
      case 'ATTRIBUTED_TO':
        return 'attributed in source to';
      case 'CITES':
        return 'cites reference';
      case 'ARCHIVE_LINK':
        return 'documented link';
      case 'SAME_ARCHIVAL_RECORD':
        return 'same archival record';
      default:
        return value.replaceAll('_', ' ').toLowerCase();
    }
  }
}
