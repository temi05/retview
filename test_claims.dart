// ignore_for_file: avoid_print, prefer_interpolation_to_compose_strings
import 'dart:io';
import 'dart:convert';
import 'package:http/http.dart' as http;

class MyHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback =
          (X509Certificate cert, String host, int port) => true;
  }
}

void main() async {
  HttpOverrides.global = MyHttpOverrides();

  const apiKey =
      'eyJhbGciOiJFUzI1NiIsImtpZCI6IjIwMjUwOTA0djEiLCJ0eXAiOiJKV1QifQ.eyJhY2MiOjEsImVudCI6MSwiZXhwIjoxNzg0MzM4MTYzLCJpZCI6IjAxOWJjNmZmLTEwN2UtNzM1Yi1iM2Y3LTNkMTc1NzJlMDk2YiIsImlpZCI6MTExMjAxNTgzLCJvaWQiOjEzOTI5MDgsInMiOjIwNTIsInNpZCI6ImM3ZDE0OGQwLWJlNjktNGFjYy05YWI5LTVhY2E2MGRiYWFmNSIsInQiOmZhbHNlLCJ1aWQiOjExMTIwMTU4M30.pYiluwJvlbFHCl1JCS6TNVxb2jSjfvPXabPJ7QqE4w7dsVzsxIPxRmCaL0yMYqt4y4ZQBbxvUfoBJa5tL6di7A';

  final headers = {
    'Authorization': apiKey,
    'Accept': 'application/json',
    'User-Agent': 'Mozilla/5.0',
  };

  final url =
      'https://returns-api.wildberries.ru/api/v1/claims?is_archive=false';
  print('Making request to ' + url);

  try {
    final res = await http.get(Uri.parse(url), headers: headers);
    print('StatusCode: ' + res.statusCode.toString());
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
      print('Claims total items: ' + cItems.length.toString());
      if (cItems.isNotEmpty) {
        final firstClaim = cItems.first;
        if (firstClaim is Map) {
          print('Claims item keys: ' + firstClaim.keys.toList().join(', '));
        }
        final cdump = jsonEncode(firstClaim);
        print(
          'First claim dump: ' +
              cdump.substring(0, cdump.length > 500 ? 500 : cdump.length),
        );
      }
    } else {
      print('Body: ' + res.body);
    }
  } catch (e) {
    print('Error: ' + e.toString());
  }
}
