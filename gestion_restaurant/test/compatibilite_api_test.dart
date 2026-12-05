import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_restaurant/donnees/api.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('sans réinitialisation, aucun en-tête X-Epoque (compatible avec un serveur 2.2)', () async {
    final entetes = <Map<String, String>>[];
    final api = Api(
      base: Uri.parse('https://exemple.test/api/'),
      client: MockClient((r) async {
        entetes.add(r.headers);
        return http.Response(jsonEncode({'docs': [], 'rev': 0}), 200);
      }),
    );
    await api.pull(0);
    expect(entetes.single.keys.map((k) => k.toLowerCase()), isNot(contains('x-epoque')));
    api.epoque = 2;
    await api.pull(0);
    expect(entetes.last['x-epoque'], '2');
  });
}
