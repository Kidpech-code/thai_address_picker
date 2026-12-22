import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thai_address_picker/thai_address_picker.dart';

import '../helpers/fake_asset_bundle.dart';

/// Wraps [FakeAssetBundle]: counts loads, can hold them behind [gate] and
/// fail the first load of any key matching [failOnce].
class ControlledBundle extends Fake implements AssetBundle {
  ControlledBundle({this.gate, this.failOnce});

  final Completer<void>? gate;
  String? failOnce;
  int loads = 0;
  final _inner = FakeAssetBundle();

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    loads++;
    if (gate != null) await gate!.future;
    if (failOnce != null && key.endsWith(failOnce!)) {
      failOnce = null;
      throw Exception('Unable to load asset: $key');
    }
    return _inner.loadString(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final repo = ThaiAddressRepository();
  setUp(repo.resetForTesting);

  test('concurrent initialize() loads the core assets only once', () async {
    final bundle = ControlledBundle();
    await Future.wait([
      repo.initialize(bundle: bundle, useIsolate: false),
      repo.initialize(bundle: bundle, useIsolate: false),
    ]);
    expect(bundle.loads, 4);
  });

  test(
    'failed initialize() throws AddressInitializationException and can retry',
    () async {
      final bundle = ControlledBundle(failOnce: '/provinces.json');
      await expectLater(
        repo.initialize(bundle: bundle, useIsolate: false),
        throwsA(isA<AddressInitializationException>()),
      );
      expect(repo.isInitialized, isFalse);
      await repo.initialize(bundle: bundle, useIsolate: false);
      expect(repo.isInitialized, isTrue);
    },
  );

  test('village load failure is not cached forever', () async {
    final bundle = ControlledBundle(failOnce: '/villages.json');
    await repo.initialize(bundle: bundle, useIsolate: false);
    await expectLater(repo.searchVillages('บ้าน'), throwsA(anything));
    expect(await repo.searchVillages('บ้าน'), isNotEmpty);
  });

  test(
    'districts/sub-districts by parent come from a prebuilt index',
    () async {
      await repo.initialize(bundle: FakeAssetBundle(), useIsolate: false);
      expect(
        identical(
          repo.getDistrictsByProvince(1),
          repo.getDistrictsByProvince(1),
        ),
        isTrue,
      );
      expect(
        identical(
          repo.getSubDistrictsByDistrict(1001),
          repo.getSubDistrictsByDistrict(1001),
        ),
        isTrue,
      );
      expect(repo.getDistrictsByProvince(999), isEmpty);
    },
  );

  test('controller disposed during initialize() does not throw', () async {
    final gate = Completer<void>();
    final controller = ThaiAddressController(repository: repo);
    final init = controller.initialize(
      bundle: ControlledBundle(gate: gate),
      useIsolate: false,
    );
    controller.dispose();
    gate.complete();
    await expectLater(init, completes);
  });

  test('controller initialize() can be retried after a failure', () async {
    final bundle = ControlledBundle(failOnce: '/districts.json');
    final controller = ThaiAddressController(repository: repo);
    await expectLater(
      controller.initialize(bundle: bundle, useIsolate: false),
      throwsA(anything),
    );
    await controller.initialize(bundle: bundle, useIsolate: false);
    expect(controller.isReady, isTrue);
    controller.dispose();
  });
}
