import 'app_language.dart';

/// Public facing names for historical values stored in English or as codes.
///
/// The archives are stored in English. In English they are shown as recorded,
/// apart from codes and empty values; in French the common terms are
/// translated.
class PublicLabels {
  static String vessel(String value) {
    final text = value.trim();
    if (text.isEmpty || text.toLowerCase() == 'unnamed vessel') {
      return tr('Vessel with no recorded name', 'Navire sans nom consigné');
    }
    if (text == '?') return tr('Name not recorded', 'Nom non renseigné');
    return text;
  }

  static String flag(String value) {
    final text = value.trim();
    if (text.isEmpty || text == '?') {
      return tr('Not recorded', 'Non renseigné');
    }
    if (!AppLocale.isFrench) return text;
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
    if (text.isEmpty || text == '?') {
      return tr('Place not specified', 'Lieu non précisé');
    }
    if (!AppLocale.isFrench) {
      // "Africa., port unspecified" is how the source abbreviates the region.
      return text.replaceAll('Africa.,', 'Africa,');
    }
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
        return tr('Captain', 'Capitaine');
      case 'owner':
        return tr('Vessel owner', 'Armateur');
      case 'liberated_african':
        return tr(
          'Liberated person listed in a register',
          'Personne libérée inscrite dans un registre',
        );
      case 'abolitionist_author':
        return tr(
          'Abolitionist · published narrative',
          'Abolitionniste · récit publié',
        );
      case 'survivor_narrator':
        return tr('Survivor narrative', 'Récit de survivant');
      case 'rebel_leader':
        return tr('Resistance leader', 'Leader de Résistance');
      case '':
        return tr('Documented individual', 'Individu documenté');
      default:
        return value.replaceAll('_', ' ');
    }
  }

  /// Sex and age group as written in the registers.
  static String gender(String value) {
    switch (value.trim().toLowerCase()) {
      case 'male':
        return tr('man', 'homme');
      case 'female':
        return tr('woman', 'femme');
      case 'boy':
        return tr('boy', 'garçon');
      case 'girl':
        return tr('girl', 'fille');
      default:
        return value.trim();
    }
  }

  /// Origin as recorded for a person. The registers of liberated Africans
  /// often give none; the database then carries the register's name instead.
  static String origin(String value) {
    final text = value.trim();
    if (text.isEmpty) return tr('Not specified', 'Non précisée');
    if (text.toLowerCase() == 'liberated african register') {
      return tr(
        'Not specified in the register',
        'Non précisée dans le registre',
      );
    }
    return text;
  }

  static String entityType(String value) {
    switch (value.toLowerCase()) {
      case 'person':
      case 'captain':
      case 'owner':
        return tr('Person', 'Personne');
      case 'vessel':
        return tr('Vessel', 'Navire');
      case 'voyage':
        return 'Voyage';
      case 'place':
        return tr('Place', 'Lieu');
      case 'archivesource':
        return tr('Archive source', 'Source d’archive');
      case 'archive':
        return 'Archive';
      case 'documented_person':
        return tr('Recorded person', 'Personne consignée');
      case 'vessel_name':
        return tr('Recorded vessel name', 'Nom de navire consigné');
      case 'place_mention':
      case 'region_mention':
        return tr('Recorded place', 'Lieu consigné');
      case 'source_citation':
        return tr('Archive reference', 'Référence d’archive');
      case 'enslaver_attribution':
        return tr('Historical attribution', 'Attribution historique');
      case 'unresolved_voyage_reference':
        return tr(
          'Voyage reference to verify',
          'Référence de voyage à vérifier',
        );
      default:
        return value;
    }
  }

  static String relation(String value) {
    switch (value.toUpperCase()) {
      case 'TRAVELED_ON':
        return tr('travelled aboard', 'a voyagé à bord de');
      case 'OPERATED_VOYAGE':
        return tr('made the voyage', 'a assuré le voyage');
      case 'COMMANDED':
        return tr('commanded', 'commandait');
      case 'OWNED_VOYAGE':
        return tr('owned the voyage', 'était propriétaire du voyage');
      case 'EMBARKED_AT':
        return tr('departed from', 'a quitté');
      case 'DISEMBARKED_AT':
        return tr('arrived at', 'est arrivé à');
      case 'DOCUMENTED_IN':
      case 'PERSON_DOCUMENTED_IN':
        return tr('is mentioned in', 'est mentionné dans');
      case 'RECORDED_IN_VOYAGE':
        return tr(
          'is explicitly linked to this voyage',
          'est explicitement associé à ce voyage',
        );
      case 'RECORDED_ON_NAMED_VESSEL':
        return tr(
          'is linked to this vessel name in the source',
          'est associé à ce nom de navire dans la source',
        );
      case 'RECORDED_AT_PLACE':
        return tr(
          'is linked to this place in the source',
          'est associé à ce lieu dans la source',
        );
      case 'HAS_RECORDED_LABEL':
        return tr(
          'carries this label in the source',
          'porte ce libellé dans la source',
        );
      case 'ATTRIBUTED_TO':
        return tr(
          'is attributed in the source to',
          'est attribué dans la source à',
        );
      case 'CITES':
        return tr('cites this reference', 'cite cette référence');
      case 'ARCHIVE_LINK':
        return tr('recorded link', 'lien consigné');
      case 'SAME_ARCHIVAL_RECORD':
        return tr(
          'refers to the same archival identifier',
          'renvoie au même identifiant documentaire',
        );
      default:
        return value.replaceAll('_', ' ').toLowerCase();
    }
  }
}
