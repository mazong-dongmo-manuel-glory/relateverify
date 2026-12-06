import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:relateverify_desktop/data/models/graphrag.dart';
import 'package:relateverify_desktop/data/models/person.dart';
import 'package:relateverify_desktop/main.dart';
import 'package:relateverify_desktop/ui/presentation/app_language.dart';
import 'package:relateverify_desktop/ui/presentation/public_labels.dart';
import 'package:relateverify_desktop/ui/presentation/result_pager.dart';

void main() {
  // The interface follows the system locale by default; each test states the
  // language it checks.
  setUp(() => AppLocale.language.value = AppLanguage.en);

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
      'Sea routes',
      'People',
      'History assistant',
      'Historical links',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('the sidebar switch changes the interface language', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const RelateVerifyApp());
    await tester.pump();
    expect(find.text('Sea routes'), findsOneWidget);

    await tester.tap(find.text('Français'));
    await tester.pump();
    for (final label in [
      'Voyages',
      'Routes maritimes',
      'Personnes',
      'Assistant historique',
      'Liens historiques',
    ]) {
      expect(find.text(label), findsOneWidget);
    }

    await tester.tap(find.text('English'));
    await tester.pump();
    expect(find.text('Historical links'), findsOneWidget);
  });

  testWidgets('startup failure is shown instead of a blank window', (
    tester,
  ) async {
    await tester.pumpWidget(
      const StartupErrorApp(details: 'librelateverify.dylib not found'),
    );
    expect(find.text('The archives could not be opened'), findsOneWidget);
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
    expect(find.text('21–40 of 45  ·  page 2 / 3'), findsOneWidget);
    await tester.tap(find.text('Next'));
    expect(requested, 3);
    await tester.tap(find.text('Previous'));
    expect(requested, 1);

    // Last page: the range stops at the total and "Next" is disabled.
    requested = null;
    await tester.pumpWidget(pager(3, 45));
    expect(find.text('41–45 of 45  ·  page 3 / 3'), findsOneWidget);
    await tester.tap(find.text('Next'));
    expect(requested, isNull);

    await tester.pumpWidget(pager(1, 20));
    expect(find.text('Next'), findsNothing);

    AppLocale.language.value = AppLanguage.fr;
    await tester.pumpWidget(pager(2, 45));
    expect(find.text('21–40 sur 45  ·  page 2 / 3'), findsOneWidget);
    expect(find.text('Suivant'), findsOneWidget);
  });

  test('public labels show the archives as recorded in English', () {
    expect(PublicLabels.role('captain'), 'Captain');
    expect(PublicLabels.role('owner'), 'Vessel owner');
    expect(PublicLabels.role(''), 'Documented individual');
    expect(PublicLabels.gender('girl'), 'girl');
    expect(PublicLabels.gender('male'), 'man');
    expect(
      PublicLabels.origin('Liberated African register'),
      'Not specified in the register',
    );
    expect(PublicLabels.flag('USA'), 'USA');
    expect(PublicLabels.flag('Portugal / Brazil'), 'Portugal / Brazil');
    expect(PublicLabels.flag(''), 'Not recorded');
    expect(
      PublicLabels.place('Africa., port unspecified'),
      'Africa, port unspecified',
    );
    expect(PublicLabels.vessel(''), 'Vessel with no recorded name');
    expect(PublicLabels.relation('TRAVELED_ON'), 'travelled aboard');
  });

  test('public labels translate the archives in French', () {
    AppLocale.language.value = AppLanguage.fr;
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
