// ignore_for_file: avoid_print, prefer_interpolation_to_compose_strings
import 'dart:convert';
import 'package:http/http.dart' as http;

void main() async {
  const apiKey =
      'eyJhbGciOiJFUzI1NiIsImtpZCI6IjIwMjUwOTA0djEiLCJ0eXAiOiJKV1QifQ.eyJhY2MiOjEsImVudCI6MSwiZXhwIjoxNzg0MzM4MTYzLCJpZCI6IjAxOWJjNmZmLTEwN2UtNzM1Yi1iM2Y3LTNkMTc1NzJlMDk2YiIsImlpZCI6MTExMjAxNTgzLCJvaWQiOjEzOTI5MDgsInMiOjIwNTIsInNpZCI6ImM3ZDE0OGQwLWJlNjktNGFjYy05YWI5LTVhY2E2MGRiYWFmNSIsInQiOmZhbHNlLCJ1aWQiOjExMTIwMTU4M30.pYiluwJvlbFHCl1JCS6TNVxb2jSjfvPXabPJ7QqE4w7dsVzsxIPxRmCaL0yMYqt4y4ZQBbxvUfoBJa5tL6di7A';

  final headers = {'Authorization': apiKey, 'Accept': 'application/json'};

  print('Testing WB returns API...');
  try {
    final url =
        'https://seller-analytics-api.wildberries.ru/api/v1/analytics/goods-return?dateFrom=2024-03-01&dateTo=2024-03-30';
    final res = await http.get(Uri.parse(url), headers: headers);
    print('Analytics GET statusCode: ${res.statusCode}');
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      print('Analytics type:${decoded.runtimeType}');
      List<dynamic> items = [];
      if (decoded is Map && decoded.containsKey('data')) {
        items = decoded['data'] as List;
      } else if (decoded is List) {
        items = decoded;
      }

      print('Analytics total items: ${items.length}');
      if (items.isNotEmpty) {
        final firstItem = items.first;
        if (firstItem is Map) {
          print('Keys in item: ${firstItem.keys.toList()}');
        }
        final dump = jsonEncode(firstItem);
        print(
          'First item dump: ${dump.substring(0, dump.length > 500 ? 500 : dump.length)}',
        );
      }
    } else {
      print('Analytics Body: ${res.body}');
    }
  } catch (e) {
    print('Analytics Error: $e');
  }

  print('\nTesting WB claims API...');
  try {
    final claimsUrl =
        'https://returns-api.wildberries.ru/api/v1/claims?is_archive=false';
    final res = await http.get(Uri.parse(claimsUrl), headers: headers);
    print('Claims GET statusCode: ${res.statusCode}');
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      List<dynamic> cItems = [];
      if (decoded is Map && decoded.containsKey('claims')) {
        cItems = decoded['claims'] as List;
      } else if (decoded is Map && decoded.containsKey('data')) {
        cItems = decoded['data'] as List;
      } else if (decoded is List) {
        cItems = decoded;
      }
      print('Claims total items: ${cItems.length}');
      if (cItems.isNotEmpty) {
        final firstClaim = cItems.first;
        if (firstClaim is Map) {
          print('Claims item keys: ${firstClaim.keys.toList()}');
        }
        final cdump = jsonEncode(firstClaim);
        print(
          'First claim dump: ${cdump.substring(0, cdump.length > 500 ? 500 : cdump.length)}',
        );
      }
    } else {
      print('Claims Body: ${res.body}');
    }
  } catch (e) {
    print('Claims Error: $e');
  }
}
