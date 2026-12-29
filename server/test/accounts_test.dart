import 'dart:convert';
import 'dart:io';

import 'package:server/server.dart';
import 'package:test/test.dart';

void main() {
  late HttpServer server;
  late List<String> calls; // "METHOD path body", in order
  late Map<String, String> accounts; // email -> id

  setUp(() async {
    calls = [];
    accounts = {};
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final text = await utf8.decoder.bind(request).join();
      calls.add('${request.method} ${request.uri} $text'.trim());
      final response = request.response..headers.contentType = ContentType.json;
      if (request.headers.value('Authorization') != 'Bearer key') {
        response.statusCode = 401;
      } else if (request.method == 'POST') {
        final email = (jsonDecode(text) as Map)['email'] as String;
        if (accounts.containsKey(email)) {
          response
            ..statusCode = 422
            ..write('{"error_code": "email_exists"}');
        } else {
          accounts[email] = 'id-${accounts.length + 1}';
          response.write(jsonEncode({'id': accounts[email]}));
        }
      } else if (request.method == 'GET') {
        response.write(
          jsonEncode({
            'users': [
              for (final e in accounts.entries) {'id': e.value, 'email': e.key},
            ],
          }),
        );
      } else {
        response.write('{}');
      }
      await response.close();
    });
  });
  tearDown(() => server.close(force: true));

  AuthAdmin admin({String key = 'key'}) =>
      AuthAdmin(Uri.parse('http://127.0.0.1:${server.port}'), key);

  test('a new account: made, its email confirmed', () async {
    final auth = admin();
    addTearDown(auth.close);
    expect(await auth.ensureUser('a@example.org', 'secret12'), 'id-1');
    expect(calls, [
      'POST /admin/users '
          '{"email":"a@example.org","password":"secret12","email_confirm":true}',
    ]);
  });

  test('an account that exists: found, given the password', () async {
    accounts['a@example.org'] = 'id-7';
    final auth = admin();
    addTearDown(auth.close);
    expect(await auth.ensureUser('A@example.org', 'secret34'), 'id-7');
    expect(calls.skip(1), [
      'GET /admin/users?page=1&per_page=200',
      'PUT /admin/users/id-7 {"password":"secret34"}',
    ]);
  });

  test('a wrong key: refused, saying so', () async {
    final auth = admin(key: 'wrong');
    addTearDown(auth.close);
    expect(
      () => auth.ensureUser('a@example.org', 'secret12'),
      throwsA(isA<StateError>()),
    );
  });
}
