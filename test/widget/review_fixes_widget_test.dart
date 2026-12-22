import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thai_address_picker/thai_address_picker.dart';

import '../unit/review_fixes_test.dart' show ControlledBundle;
import '../helpers/fake_asset_bundle.dart';

/// Fails the first initialize(), then delegates to [real].
class FlakyRepo extends Fake implements IThaiAddressRepository {
  FlakyRepo(this.real);
  final ThaiAddressRepository real;
  int calls = 0;

  @override
  Future<void> initialize({AssetBundle? bundle, bool useIsolate = true}) async {
    if (calls++ == 0) throw Exception('boom');
  }

  @override
  bool get isInitialized => calls > 1;
  @override
  List<Province> get provinces => real.provinces;
  @override
  List<District> getDistrictsByProvince(int id) =>
      real.getDistrictsByProvince(id);
  @override
  List<SubDistrict> getSubDistrictsByDistrict(int id) =>
      real.getSubDistrictsByDistrict(id);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final repo = ThaiAddressRepository();

  setUp(() async {
    repo.resetForTesting();
    await repo.initialize(bundle: FakeAssetBundle(), useIsolate: false);
  });

  Widget app(Widget child, {ThemeData? theme}) => MaterialApp(
    theme: theme,
    home: Scaffold(body: child),
  );

  Widget opener({bool useThai = true}) => Builder(
    builder: (context) => ElevatedButton(
      onPressed: () => ThaiAddressPicker.showBottomSheet(
        context: context,
        repository: repo,
        useThai: useThai,
      ),
      child: const Text('open'),
    ),
  );

  testWidgets('picker close button has a tooltip', (tester) async {
    await tester.pumpWidget(app(opener()));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final close = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.close),
    );
    expect(close.tooltip, isNotEmpty);
  });

  testWidgets('bottom sheet fits in landscape with the keyboard open', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(opener()));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('zip-code-not-found error follows the label language', (
    tester,
  ) async {
    final ctrl = ThaiAddressController(repository: repo);
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      app(
        ThaiAddressForm(
          controller: ctrl,
          useThai: false,
          showZipCodeAutocomplete: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '99999');
    await tester.pump();
    expect(find.text('Zip code not found'), findsOneWidget);
    expect(find.text('ไม่พบรหัสไปรษณีย์นี้'), findsNothing);
  });

  testWidgets('zip-code fields accept digits only', (tester) async {
    final ctrl = ThaiAddressController(repository: repo);
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      app(ThaiAddressForm(controller: ctrl, showZipCodeAutocomplete: false)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '1a0b2');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '102',
    );

    await tester.pumpWidget(app(ZipCodeAutocomplete(repository: repo)));
    await tester.enterText(find.byType(TextField), '1a0b2');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '102',
    );
  });

  testWidgets('form shows a localized load error with a working retry', (
    tester,
  ) async {
    final ctrl = ThaiAddressController(repository: FlakyRepo(repo));
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      app(ThaiAddressForm(controller: ctrl, useThai: false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not load address data'), findsOneWidget);
    expect(find.textContaining('Exception'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Province'), findsOneWidget);
  });

  testWidgets('dark mode chips use the colour scheme container colours', (
    tester,
  ) async {
    final theme = ThemeData(brightness: Brightness.dark);
    await tester.pumpWidget(
      app(ZipCodeAutocomplete(repository: repo), theme: theme),
    );
    await tester.enterText(find.byType(TextField), '102');
    await tester.pumpAndSettle();
    final chip = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('10200').last,
            matching: find.byType(Container),
          )
          .first,
    );
    expect(
      (chip.decoration as BoxDecoration).color,
      theme.colorScheme.primaryContainer,
    );
  });

  testWidgets('village subtitle follows the label language', (tester) async {
    await tester.pumpWidget(
      app(VillageAutocomplete(repository: repo, useThai: false)),
    );
    await tester.runAsync(() => repo.searchVillages('บ้าน'));
    await tester.enterText(find.byType(TextField), 'บ้าน');
    await tester.pumpAndSettle();
    expect(find.text('Zip Code: 10200'), findsWidgets);
    expect(find.textContaining('รหัสไปรษณีย์'), findsNothing);
  });

  testWidgets('village search errors do not escape the widget', (tester) async {
    repo.resetForTesting();
    await repo.initialize(
      bundle: ControlledBundle(failOnce: '/villages.json'),
      useIsolate: false,
    );
    await tester.pumpWidget(app(VillageAutocomplete(repository: repo)));
    await tester.enterText(find.byType(TextField), 'บ้าน');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
