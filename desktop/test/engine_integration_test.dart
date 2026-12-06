import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:relateverify_desktop/core/ffi/go_engine.dart';
import 'package:relateverify_desktop/data/services/api_service.dart';

/// End-to-end checks through the real FFI library and the `.rl` store, run on
/// background isolates exactly as the app does. Skipped when the library has
/// not been built (`make build-macos` / `build-linux` / `build-windows`).
void main() {
  final repo = p.dirname(Directory.current.path);
  final libraryName = Platform.isMacOS
      ? 'librelateverify.dylib'
      : Platform.isWindows
      ? 'relateverify.dll'
      : 'librelateverify.so';
  final library = File(p.join(repo, 'bin', libraryName));
  final database = File(p.join(repo, 'data', 'slavery_archives_enriched.rl'));
  final skip = !library.existsSync()
      ? 'native library not built: ${library.path}'
      : !database.existsSync()
      ? 'archive bundle missing: ${database.path}'
      : null;

  final api = ApiService();

  setUpAll(() async {
    if (skip != null) return;
    await GoEmbeddedEngine.instance.initialize(databasePath: database.path);
  });

  test('voyages: flag filter and paging', () async {
    final usa = await api.getVoyages(flag: 'USA', limit: 20);
    expect(usa.total, greaterThan(2000));
    expect(usa.voyages, hasLength(20));
    expect(usa.voyages.every((v) => v.nationalCarrier.contains('USA')), isTrue);

    final next = await api.getVoyages(flag: 'USA', limit: 20, offset: 20);
    final firstIds = usa.voyages.map((v) => v.id).toSet();
    expect(next.voyages.any((v) => firstIds.contains(v.id)), isFalse);
  }, skip: skip);

  test('people: captains, owners and recorded origins', () async {
    final captains = await api.getPersons(role: 'captain', limit: 5);
    expect(captains.total, greaterThan(10000));
    expect(captains.persons.first.role, 'captain');
    expect(captains.persons.first.voyageCount, greaterThan(0));

    final owners = await api.getPersons(role: 'owner', limit: 5);
    expect(owners.total, greaterThan(5000));

    final detailed = await api.getPersons(
      role: 'abolitionist_author,survivor_narrator,rebel_leader',
    );
    expect(detailed.total, detailed.persons.length);
    expect(
      detailed.persons.map((person) => person.canonicalName),
      contains('Olaudah Equiano'),
    );

    for (final origin in ['Lucumi', 'Congo', 'Carabali', 'Mandinga']) {
      final res = await api.getPersons(ethnonym: origin, limit: 1);
      expect(res.total, greaterThan(100), reason: origin);
    }
  }, skip: skip);

  test('links: a voyage node can be expanded', () async {
    final found = await api.searchGraph('Aurore', limit: 18);
    expect(found.nodes, isNotEmpty);
    final voyage = found.nodes.firstWhere((n) => n.label == 'Voyage');
    final expanded = await api.expandGraph(voyage.id);
    expect(expanded.nodes.length, greaterThan(3));
    expect(expanded.edges, isNotEmpty);
  }, skip: skip);

  test('map: examples carry a readable year', () async {
    final map = await api.getArchiveMapData();
    expect(map.places, isNotEmpty);
    expect(map.routes, isNotEmpty);
    final examples = map.places.expand(
      (place) => [...place.voyageExamples, ...place.vesselExamples],
    );
    expect(examples, isNotEmpty);
    expect(examples.where((e) => e.contains('%!')), isEmpty);
  }, skip: skip);

  test('assistant: scoped counts and evidence without the model', () async {
    final cuba = await api.retrieveAgentContext(
      'Combien de captifs ont été débarqués à Cuba en 1820 ?',
    );
    expect(cuba['tool_used'], startsWith('aggregate_voyages'));
    expect(cuba['fallback_summary'], contains('En 1820'));

    // The summary follows the language of the question.
    final jamaica = await api.retrieveAgentContext(
      'How many voyages reached Jamaica between 1780 and 1790?',
    );
    expect(jamaica['tool_used'], startsWith('aggregate_voyages'));
    expect(jamaica['fallback_summary'], contains('Between 1780 and 1790'));

    // A vessel absent from the archives is reported as unverified.
    final invented = await api.retrieveAgentContext(
      'In 1811, the brig Étoile-du-Matin disembarked 320 captives at Charleston.',
    );
    expect(invented['verdict'], 'UNVERIFIED');

    final equiano = await api.retrieveAgentContext(
      'Qui était Olaudah Equiano ?',
    );
    expect(equiano['verdict'], 'VERIFIED');
    expect(equiano['answer'], isNotEmpty);
  }, skip: skip);

  test('console: reads run, writes are refused', () async {
    final read = await api.executeCypher(
      "MATCH (n:ArchiveNode) WHERE n.dataset = 'trans-atlantic' RETURN count(n) AS c",
    );
    expect(read['rows'], isNotEmpty);
    expect(
      () => api.executeCypher('MATCH (n) DETACH DELETE n'),
      throwsA(isA<Exception>()),
    );
  }, skip: skip);
}
