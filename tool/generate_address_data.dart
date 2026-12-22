// Regenerates assets/data/raw/{provinces,districts,sub_districts,villages}.json
// from the DOPA dataset served by api.kidpech.app (the API behind
// thai_address_plus).  Run from the package root:
//
//   dart run tool/generate_address_data.dart
//
// - IDs become DOPA codes (pcode without "TH"), e.g. TH100101 -> 100101.
// - geography_id is carried over from the current provinces.json because the
//   API uses a different region scheme than geographies.json.
// - Bangkok districts keep the package's "เขต"/"Khet " prefix.
// - villages.json keeps its own rows (the API has no moo numbers); each
//   village is re-pointed to the new sub-district by name, and villages whose
//   sub-district cannot be found are dropped and reported.
import 'dart:convert';
import 'dart:io';

const _base = 'https://api.kidpech.app/api/v1/geo';
const _raw = 'assets/data/raw';
final _http = HttpClient()..userAgent = 'thai_address_picker-data-tool';

Future<List<Map<String, dynamic>>> _get(String path) async {
  for (var attempt = 0; attempt < 20; attempt++) {
    final res = await (await _http.getUrl(Uri.parse('$_base$path'))).close();
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode == 429) {
      final wait = int.tryParse(res.headers.value('retry-after') ?? '') ?? 30;
      stderr.writeln('429 on $path, waiting ${wait}s');
      await Future<void>.delayed(Duration(seconds: wait + 1));
      continue;
    }
    if (res.statusCode != 200) {
      throw HttpException('GET $path -> ${res.statusCode}: $body');
    }
    return (jsonDecode(body)['data'] as List).cast<Map<String, dynamic>>();
  }
  throw HttpException('GET $path: too many 429 responses');
}

int _id(String pcode) => int.parse(pcode.substring(2));

List<Map<String, dynamic>> _read(String file) =>
    (jsonDecode(File('$_raw/$file').readAsStringSync()) as List)
        .cast<Map<String, dynamic>>();

void _write(String file, List<Map<String, dynamic>> rows) => File(
  '$_raw/$file',
).writeAsStringSync('[\n${rows.map(jsonEncode).join(',\n')}\n]\n');

double? _round(num? v) => v == null ? null : (v * 1000).round() / 1000;

/// Strips administrative prefixes so old/new names can be compared.
String _bare(String s) =>
    s.replaceFirst(RegExp(r'^(เขต|อำเภอ|ตำบล|แขวง|ท้องถิ่น)\s*'), '').trim();

/// True when one name contains the other or they differ by <= 2 edits.
bool _similar(String a, String b) {
  a = a.replaceAll(RegExp(r'\s+'), ' ');
  b = b.replaceAll(RegExp(r'\s+'), ' ');
  if (a.contains(b) || b.contains(a)) return true;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = [i];
    for (var j = 1; j <= b.length; j++) {
      cur.add(
        [
          prev[j] + 1,
          cur[j - 1] + 1,
          prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1),
        ].reduce((x, y) => x < y ? x : y),
      );
    }
    prev = cur;
  }
  return prev[b.length] <= 2;
}

Future<void> main() async {
  final oldProvinces = _read('provinces.json');
  final oldDistricts = _read('districts.json');
  final oldSubs = _read('sub_districts.json');
  final oldVillages = _read('villages.json');
  final geoByProvince = {
    for (final p in oldProvinces) p['id'] as int: p['geography_id'],
  };

  final apiProvinces = await _get('/provinces');
  final apiDistricts = <Map<String, dynamic>>[];
  for (final p in apiProvinces) {
    apiDistricts.addAll(await _get('/provinces/${p['pcode']}/districts'));
  }
  final apiSubs = <Map<String, dynamic>>[];
  for (var offset = 0; ; offset += 200) {
    final page = await _get('/sub-districts?limit=200&offset=$offset');
    apiSubs.addAll(page);
    if (page.length < 200) break;
  }
  _http.close();

  final provinces = [
    for (final p in apiProvinces)
      {
        'id': _id(p['pcode']),
        'name_th': p['name_th'],
        'name_en': p['name_en'],
        'geography_id':
            geoByProvince[_id(p['pcode'])] ??
            (throw StateError('No geography for ${p['pcode']}')),
      },
  ]..sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));

  final districts = [
    for (final d in apiDistricts)
      {
        'id': _id(d['pcode']),
        'name_th':
            d['province_pcode'] == 'TH10' && !d['name_th'].startsWith('เขต')
            ? 'เขต${d['name_th']}'
            : d['name_th'],
        'name_en':
            d['province_pcode'] == 'TH10' && !d['name_en'].startsWith('Khet ')
            ? 'Khet ${d['name_en']}'
            : d['name_en'],
        'province_id': _id(d['province_pcode']),
      },
  ]..sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));

  final subs = [
    for (final s in apiSubs)
      {
        'id': _id(s['pcode']),
        'zip_code': int.parse(s['zip_code']),
        'name_th': s['name_th'],
        'name_en': s['name_en'],
        'district_id': _id(s['district_pcode']),
        'lat': _round(s['centroid_lat']),
        'long': _round(s['centroid_lng']),
      },
  ]..sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));

  // ── Integrity checks ────────────────────────────────────────────────────
  final provinceIds = {for (final p in provinces) p['id']};
  final districtIds = {for (final d in districts) d['id']};
  final subIds = {for (final s in subs) s['id']};
  for (final d in districts) {
    if (!provinceIds.contains(d['province_id'])) throw StateError('$d');
  }
  for (final s in subs) {
    if (!districtIds.contains(s['district_id'])) throw StateError('$s');
  }
  final emptyDistricts = districtIds.difference({
    for (final s in subs) s['district_id'],
  });
  if (emptyDistricts.isNotEmpty) {
    throw StateError('Districts without sub-districts: $emptyDistricts');
  }

  // ── Re-point villages to the new sub-district ids ──────────────────────
  final oldDistrictById = {for (final d in oldDistricts) d['id'] as int: d};
  final oldSubById = {for (final s in oldSubs) s['id'] as int: s};
  final newSubById = {for (final s in subs) s['id'] as int: s};
  final newDistrictById = {for (final d in districts) d['id'] as int: d};
  // province id -> bare sub-district name -> new sub-district ids
  final byProvinceName = <int, Map<String, List<int>>>{};
  final byDistrictName = <String, int>{}; // "bareDistrict|bareSub" -> id
  for (final s in subs) {
    final d = newDistrictById[s['district_id']]!;
    final name = _bare(s['name_th']);
    byProvinceName
        .putIfAbsent(d['province_id'], () => {})
        .putIfAbsent(name, () => [])
        .add(s['id']);
    byDistrictName['${d['province_id']}|${_bare(d['name_th'])}|$name'] =
        s['id'];
  }

  int? remap(int oldId) {
    final old = oldSubById[oldId];
    final same = newSubById[oldId];
    // Some villages already used DOPA codes of sub-districts that the old
    // sub_districts.json lacked (e.g. Bangkok khwaeng created 2559-2564).
    if (old == null) return same == null ? null : oldId;
    final name = _bare(old['name_th']);
    if (same != null && _bare(same['name_th']) == name) return oldId;
    final oldDistrict = oldDistrictById[old['district_id']];
    if (oldDistrict == null) return null;
    final provinceId = oldDistrict['province_id'] as int;
    final exact =
        byDistrictName['$provinceId|${_bare(oldDistrict['name_th'])}|$name'];
    if (exact != null) return exact;
    // Sub-district moved to a newly created district in the same province.
    final candidates = byProvinceName[provinceId]?[name];
    if (candidates != null && candidates.length == 1) return candidates.single;
    // Same code, same district, name only re-spelled (วัดไทร -> วัดไทรย์).
    if (same != null &&
        _bare(newDistrictById[same['district_id']]!['name_th']) ==
            _bare(oldDistrict['name_th']) &&
        _similar(name, _bare(same['name_th']))) {
      return oldId;
    }
    return null;
  }

  final remapCache = <int, int?>{};
  final villages = <Map<String, dynamic>>[];
  final dropped = <int, int>{};
  for (final v in oldVillages) {
    final oldSub = v['sub_district_id'] as int;
    final newSub = remapCache.putIfAbsent(oldSub, () => remap(oldSub));
    if (newSub == null) {
      dropped.update(oldSub, (n) => n + 1, ifAbsent: () => 1);
      continue;
    }
    villages.add({...v, 'sub_district_id': newSub});
  }
  for (final v in villages) {
    if (!subIds.contains(v['sub_district_id'])) throw StateError('$v');
  }

  _write('provinces.json', provinces);
  _write('districts.json', districts);
  _write('sub_districts.json', subs);
  _write('villages.json', villages);

  final droppedCount = dropped.values.fold(0, (a, b) => a + b);
  stdout
    ..writeln('provinces: ${provinces.length}')
    ..writeln('districts: ${districts.length}')
    ..writeln('sub_districts: ${subs.length}')
    ..writeln(
      'villages: ${villages.length} kept, $droppedCount dropped '
      '(old sub_district_id -> count: $dropped)',
    );
}
