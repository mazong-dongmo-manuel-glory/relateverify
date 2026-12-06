import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relateverify_desktop/data/models/graphrag.dart';
import 'package:relateverify_desktop/data/models/person.dart';
import 'package:relateverify_desktop/main.dart';
import 'package:relateverify_desktop/ui/presentation/public_labels.dart';
import 'package:relateverify_desktop/ui/presentation/result_pager.dart';

void main() {
  testWidgets('desktop shell lists the five workspaces', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // The native engine is not loaded in widget tests: the shell must still
    // come up, with each workspace reporting that its data is unavailable.
    await tester.pumpWidget(const RelateVerifyApp());
    await tester.pump();

    expect(find.text('RelateVerify'), findsOneWidget);
    for (final label in [
      'Voyages',
      'Routes maritimes',
      'Personnes',
      'Assistant historique',
      'Liens historiques',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('startup failure is shown instead of a blank window', (
    tester,
  ) async {
    await tester.pumpWidget(
      const StartupErrorApp(details: 'librelateverify.dylib not found'),
    );
    expect(find.text('Les archives n’ont pas pu être ouvertes'), findsOneWidget);
    expect(find.text('librelateverify.dylib not found'), findsOneWidget);
  });

  testWidgets('ResultPager moves between pages and hides on a single page', (
    tester,
  ) async {
    int? requested;
    Widget pager(int page, int total) => MaterialApp(
      home: Scaffold(
        body: ResultPager(
          page: page,
          pageSize: 20,
          total: total,
          onPageChanged: (p) => requested = p,
        ),
      ),
    );

    await tester.pumpWidget(pager(2, 45));
    expect(find.text('21–40 sur 45  ·  page 2 / 3'), findsOneWidget);
    await tester.tap(find.text('Suivant'));
    expect(requested, 3);
    await tester.tap(find.text('Précédent'));
    expect(requested, 1);

    // Last page: the range stops at the total and "Suivant" is disabled.
    requested = null;
    await tester.pumpWidget(pager(3, 45));
    expect(find.text('41–45 sur 45  ·  page 3 / 3'), findsOneWidget);
    await tester.tap(find.text('Suivant'));
    expect(requested, isNull);

    await tester.pumpWidget(pager(1, 20));
    expect(find.text('Suivant'), findsNothing);
  });

  test('public labels cover the values stored in the archives', () {
    expect(PublicLabels.role('captain'), 'Capitaine');
    expect(PublicLabels.role('owner'), 'Armateur');
    expect(
      PublicLabels.role('liberated_african'),
      'Personne libérée inscrite dans un registre',
    );
    expect(PublicLabels.role(''), 'Individu documenté');
    expect(PublicLabels.gender('girl'), 'fille');
    expect(PublicLabels.gender('male'), 'homme');
    expect(
      PublicLabels.origin('Liberated African register'),
      'Non précisée dans le registre',
    );
    expect(PublicLabels.origin('Lucumi Ayó'), 'Lucumi Ayó');
    expect(PublicLabels.flag('USA'), 'États-Unis');
    expect(PublicLabels.flag('Portugal / Brazil'), 'Portugal / Brésil');
  });

  test('models read the field names emitted by the Go engine', () {
    final captain = Person.fromJson({
      'id': 'cap_1',
      'canonical_name': 'Foster, William',
      'role': 'captain',
      'voyage_count': 3,
    });
    expect(captain.voyageCount, 3);
    expect(captain.africanName, isEmpty);

    final rag = GraphRAGResponse.fromJson({
      'question': 'q',
      'answer': 'a',
      'perspective_analysis': 'Colonial register',
    });
    expect(rag.perspective, 'Colonial register');
  });
}
