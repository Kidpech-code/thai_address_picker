# Thai Address Picker 🇹🇭

An **offline** Flutter address picker for Thailand: Province (จังหวัด),
District (อำเภอ/เขต), Sub-district (ตำบล/แขวง), Village (หมู่บ้าน) and Zip Code
(รหัสไปรษณีย์). All data ships with the package, so it works without a network.

> Upgrading from 1.x? 2.0 removes Riverpod and switches to DOPA codes. See the
> [migration guide in the CHANGELOG](CHANGELOG.md#200---2026-12-22).

## Features

- Cascading selection: Province → District → Sub-district → zip code auto-filled
- Reverse lookup: type a 5-digit zip code → address auto-filled
- Zip-code and village autocomplete (villages with หมู่ number, loaded lazily)
- Ready-made form, bottom sheet and dialog, or use the data only
- No state-management dependency: `ThaiAddressController` is a `ValueNotifier`
- Thai and English labels, all text overridable via `ThaiAddressLabels`
- JSON parsed in a background isolate; lookups use prebuilt indexes

## Screenshots

<p align="center">
  <img src="https://raw.githubusercontent.com/Kidpech-code/thai_address_picker/main/assets/images/screenshot_1.png" width="200" />
  <img src="https://raw.githubusercontent.com/Kidpech-code/thai_address_picker/main/assets/images/screenshot_2.png" width="200" />
  <img src="https://raw.githubusercontent.com/Kidpech-code/thai_address_picker/main/assets/images/screenshot_3.png" width="200" />
  <img src="https://raw.githubusercontent.com/Kidpech-code/thai_address_picker/main/assets/images/screenshot_4.png" width="200" />
</p>
<p align="center">
  <img src="https://raw.githubusercontent.com/Kidpech-code/thai_address_picker/main/assets/images/screenshot_5.png" width="200" />
  <img src="https://raw.githubusercontent.com/Kidpech-code/thai_address_picker/main/assets/images/screenshot_6.png" width="200" />
  <img src="https://raw.githubusercontent.com/Kidpech-code/thai_address_picker/main/assets/images/screenshot_7.png" width="200" />
  <img src="https://raw.githubusercontent.com/Kidpech-code/thai_address_picker/main/assets/images/screenshot_8.png" width="200" />
</p>

## Installation

```yaml
dependencies:
  thai_address_picker: ^2.0.0
```

## Usage

### Form

```dart
import 'package:thai_address_picker/thai_address_picker.dart';

class AddressPage extends StatefulWidget {
  const AddressPage({super.key});
  @override
  State<AddressPage> createState() => _AddressPageState();
}

class _AddressPageState extends State<AddressPage> {
  final _controller = ThaiAddressController(
    repository: ThaiAddressRepository(),
  );

  @override
  void initState() {
    super.initState();
    _controller.initialize(); // loads the bundled data once per app
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThaiAddressForm(
      controller: _controller,
      useThai: true, // false for English labels and names
      onChanged: (address) => debugPrint(address.provinceTh),
    );
  }
}
```

Read the result any time with `_controller.toThaiAddress()`. To show a saved
address, call `_controller.setFromThaiAddress(saved)` after `initialize()`
completes, or use `selectProvince` / `selectDistrict` / `selectSubDistrict`.

Set `showZipCodeAutocomplete: false` for a plain zip-code text field.

### Bottom sheet or dialog

```dart
final address = await ThaiAddressPicker.showBottomSheet(context: context);
// or
final address = await ThaiAddressPicker.showDialog(context: context);

if (address != null) {
  print('${address.subDistrictTh} ${address.districtTh} '
      '${address.provinceTh} ${address.zipCode}');
}
```

Both accept `initialAddress`, `useThai`, `labels` and an optional `repository`.

### Zip-code autocomplete

```dart
ZipCodeAutocomplete(
  repository: ThaiAddressRepository(), // initialize() it first
  onSuggestionSelected: (s) =>
      print('${s.zipCode} ${s.subDistrict.nameTh} ${s.province?.nameTh}'),
)
```

### Village autocomplete

```dart
VillageAutocomplete(
  repository: ThaiAddressRepository(), // initialize() it first
  onSuggestionSelected: (s) =>
      print('${s.village.nameTh} ${s.displayMoo} ${s.subDistrict?.nameTh}'),
)
```

Village data (~82,000 rows) is loaded on first search. Call
`ThaiAddressRepository().clearVillageCache()` to free it.

### Data only (your own UI)

```dart
final repo = ThaiAddressRepository();
await repo.initialize();

final provinces = repo.provinces;
final districts = repo.getDistrictsByProvince(10);       // Bangkok
final subs = repo.getSubDistrictsByDistrict(1001);       // เขตพระนคร
final byZip = repo.getSubDistrictsByZipCode('10200');
final zips = repo.searchZipCodes('102');
final villages = await repo.getVillagesBySubDistrict(500104);
```

`ThaiAddressController` exposes the same queries for the current selection
(`getAvailableDistricts()`, `getAvailableSubDistricts()`, `searchZipCodes()`),
and works with any state management: listen with `ValueListenableBuilder`,
`addListener`, or wrap it in your Provider/GetX/BLoC class.

To use another data source (an API, a database, a mock in tests), implement
`IThaiAddressRepository` and pass it to the controller and widgets.

### Labels

```dart
ThaiAddressForm(
  controller: _controller,
  labels: ThaiAddressLabels.english.copyWith(
    provinceLabel: 'State',
    zipCodeNotFound: 'Unknown postcode',
  ),
)
```

Available fields: `provinceLabel`, `districtLabel`, `subDistrictLabel`,
`zipCodeLabel`, `zipCodeHint`, `zipCodeHelper`, `zipCodeNotFound`,
`villageLabel`, `villageHint`, `villageHelper`, `pickerTitle`,
`confirmButton`, `cancelButton`, `loadError`, `retryButton`.

### Errors

`initialize()` throws `AddressInitializationException` if the assets cannot
be loaded; calling it again retries. `ThaiAddressForm` shows
`labels.loadError` with a Retry button in that case.

## Data

| Level | Count | ID |
|---|---|---|
| Province | 77 | DOPA code, e.g. `10` |
| District | 928 | DOPA code, e.g. `1001` |
| Sub-district | 7,436 | DOPA code, e.g. `100101` |
| Village | 82,172 | package ID, linked by `sub_district_id` |

Provinces, districts and sub-districts (names, zip codes, centroid lat/long)
come from the Department of Provincial Administration (DOPA) 2568 dataset
served by `api.kidpech.app`. Each sub-district has one primary zip code.
To refresh the data, run `dart run tool/generate_address_data.dart` from a
clone of the repository.

`ThaiAddress` fields: `provinceTh/En/Id`, `districtTh/En/Id`,
`subDistrictTh/En/Id`, `zipCode`, `lat`, `long`.

## Example

See [`example/`](example/): `cd example && flutter run`.

## License

MIT
