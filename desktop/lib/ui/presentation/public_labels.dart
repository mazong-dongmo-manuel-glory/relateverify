/// Public facing names for historical values stored in English or as codes.
class PublicLabels {
  static String vessel(String value) {
    final text = value.trim();
    if (text.isEmpty || text.toLowerCase() == 'unnamed vessel') {
      return 'Navire sans nom consigné';
    }
    if (text == '?') return 'Nom non renseigné';
    return text;
  }

  static String flag(String value) {
    final text = value.trim();
    if (text.isEmpty || text == '?') return 'Non renseigné';
    const labels = {
      'portugal': 'Portugal',
      'brazil': 'Brésil',
      'france': 'France',
      'great britain': 'Grande-Bretagne',
      'britain': 'Grande-Bretagne',
      'england': 'Angleterre',
      'spain': 'Espagne',
      'uruguay': 'Uruguay',
      'netherlands': 'Pays-Bas',
      'dutch': 'Pays-Bas',
      'u.s.a.': 'États-Unis',
      'usa': 'États-Unis',
      'united states': 'États-Unis',
      'denmark': 'Danemark',
      'danish': 'Danemark',
    };
    return text
        .split('/')
        .map((part) => labels[part.trim().toLowerCase()] ?? part.trim())
        .join(' / ');
  }

  static String place(String value) {
    var text = value.trim();
    if (text.isEmpty || text == '?') return 'Lieu non précisé';
    final lower = text.toLowerCase();
    if (lower == 'africa., port unspecified') {
      return 'Afrique, port non précisé';
    }
    if (lower == 'west central africa and st. helena, port unspecified') {
      return 'Afrique centrale occidentale et Sainte-Hélène, port non précisé';
    }
    const replacements = {
      'Congo River': 'Fleuve Congo',
      'Portuguese Guinea': 'Guinée portugaise',
      'Spanish Circum-Caribbean': 'Caraïbes hispaniques',
      'Isla de Pinas': 'Île de Pinos',
      'St. Helena': 'Sainte-Hélène',
      'Africa.': 'Afrique',
      'Africa': 'Afrique',
      'Americas': 'Amériques',
      'port unspecified': 'port non précisé',
      'unspecified': 'non précisé',
    };
    for (final entry in replacements.entries) {
      text = text.replaceAll(
        RegExp(RegExp.escape(entry.key), caseSensitive: false),
        entry.value,
      );
    }
    return text;
  }

  /// Role recorded for a person, captain or vessel owner.
  static String role(String value) {
    switch (value.toLowerCase()) {
      case 'captain':
        return 'Capitaine';
      case 'owner':
        return 'Armateur';
      case 'liberated_african':
        return 'Personne libérée inscrite dans un registre';
      case 'abolitionist_author':
        return 'Abolitionniste · récit publié';
      case 'survivor_narrator':
        return 'Récit de survivant';
      case 'rebel_leader':
        return 'Leader de Résistance';
      case '':
        return 'Individu documenté';
      default:
        return value.replaceAll('_', ' ');
    }
  }

  /// Sex and age group as written in the registers.
  static String gender(String value) {
    switch (value.trim().toLowerCase()) {
      case 'male':
        return 'homme';
      case 'female':
        return 'femme';
      case 'boy':
        return 'garçon';
      case 'girl':
        return 'fille';
      default:
        return value.trim();
    }
  }

  /// Origin as recorded for a person. The registers of liberated Africans
  /// often give none; the database then carries the register's name instead.
  static String origin(String value) {
    final text = value.trim();
    if (text.isEmpty) return 'Non précisée';
    if (text.toLowerCase() == 'liberated african register') {
      return 'Non précisée dans le registre';
    }
    return text;
  }

  static String entityType(String value) {
    switch (value.toLowerCase()) {
      case 'person':
      case 'captain':
      case 'owner':
        return 'Personne';
      case 'vessel':
        return 'Navire';
      case 'voyage':
        return 'Voyage';
      case 'place':
        return 'Lieu';
      case 'archivesource':
        return 'Source d’archive';
      case 'archive':
        return 'Archive';
      case 'documented_person':
        return 'Personne consignée';
      case 'vessel_name':
        return 'Nom de navire consigné';
      case 'place_mention':
      case 'region_mention':
        return 'Lieu consigné';
      case 'source_citation':
        return 'Référence d’archive';
      case 'enslaver_attribution':
        return 'Attribution historique';
      case 'unresolved_voyage_reference':
        return 'Référence de voyage à vérifier';
      default:
        return value;
    }
  }

  static String relation(String value) {
    switch (value.toUpperCase()) {
      case 'TRAVELED_ON':
        return 'a voyagé à bord de';
      case 'OPERATED_VOYAGE':
        return 'a assuré le voyage';
      case 'COMMANDED':
        return 'commandait';
      case 'OWNED_VOYAGE':
        return 'était propriétaire du voyage';
      case 'EMBARKED_AT':
        return 'a quitté';
      case 'DISEMBARKED_AT':
        return 'est arrivé à';
      case 'DOCUMENTED_IN':
      case 'PERSON_DOCUMENTED_IN':
        return 'est mentionné dans';
      case 'RECORDED_IN_VOYAGE':
        return 'est explicitement associé à ce voyage';
      case 'RECORDED_ON_NAMED_VESSEL':
        return 'est associé à ce nom de navire dans la source';
      case 'RECORDED_AT_PLACE':
        return 'est associé à ce lieu dans la source';
      case 'HAS_RECORDED_LABEL':
        return 'porte ce libellé dans la source';
      case 'ATTRIBUTED_TO':
        return 'est attribué dans la source à';
      case 'CITES':
        return 'cite cette référence';
      case 'ARCHIVE_LINK':
        return 'lien consigné';
      case 'SAME_ARCHIVAL_RECORD':
        return 'renvoie au même identifiant documentaire';
      default:
        return value.replaceAll('_', ' ').toLowerCase();
    }
  }
}
