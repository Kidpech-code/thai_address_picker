# PROGRESS — review fixes for 2.0.0 (branch fix-review-thai-address-picker)

Done:
- Bugs: init coalescing + retry, village load retry, dispose during init, seeded zip shown
- Data regenerated from DOPA 2568 via tool/generate_address_data.dart (idempotent)
- UI: localized errors + retry, dark-mode chips, close tooltip, sheet overflow, digits-only zip
- flutter_riverpod removed, version 2.0.0, CHANGELOG + migration, README rewritten, example/pubspec.yaml

Left for the owner:
- material.dart -> material_ui (needs Flutter >= 3.47)
- DropdownButtonFormField.value -> initialValue / DropdownMenu
- freezed 4 / build_runner upgrade + regenerate
- lib/src/engine (unused trigram engine): use it or delete before 2.0.0
- searchVillages ranking/debounce, options box max width, multi-zip sub-districts
