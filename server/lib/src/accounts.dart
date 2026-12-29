import 'dart:convert';
import 'dart:io';

/// The environment variables of the auth admin API: its URL (on the VPS,
/// `http://auth:9999`, Supabase's auth service on its Docker network) and
/// the service role key, which may do anything: kept apart from the
/// tick's.
const authUrlVariable = 'OPENPROVINCES_AUTH_URL';
const serviceKeyVariable = 'OPENPROVINCES_SERVICE_ROLE_KEY';

/// Supabase's auth admin API (GoTrue's `/admin/users`): accounts made by
/// hand while sign-up is off.
class AuthAdmin {
  AuthAdmin(Uri url, this.serviceKey, {HttpClient? client})
    : url = url.path.endsWith('/') ? url : url.replace(path: '${url.path}/'),
      _client = client ?? HttpClient();

  /// The API's root, ending with "/".
  final Uri url;
  final String serviceKey;
  final HttpClient _client;

  /// The id of the account [email], made with [password], or, if it
  /// exists, given that password. Its email counts as confirmed.
  Future<String> ensureUser(String email, String password) async {
    email = email.trim().toLowerCase(); // as auth keeps it
    final made = await _send('POST', 'admin/users', {
      'email': email,
      'password': password,
      'email_confirm': true,
    });
    if (made.status == 200 || made.status == 201) {
      return made.body['id'] as String;
    }
    // Already there (422, "email_exists"): find it, set its password.
    final id = await _findUser(email);
    if (id == null) {
      throw StateError('Auth refused the account: ${made.status} ${made.body}');
    }
    final changed = await _send('PUT', 'admin/users/$id', {
      'password': password,
    });
    if (changed.status != 200) {
      throw StateError(
        "Auth refused the password: ${changed.status} ${changed.body}",
      );
    }
    return id;
  }

  /// The id of the account [email] (case ignored), or null.
  Future<String?> _findUser(String email) async {
    for (var page = 1; ; page++) {
      final listed = await _send(
        'GET',
        'admin/users?page=$page&per_page=200',
        null,
      );
      if (listed.status != 200) {
        throw StateError(
          "Auth didn't list accounts: ${listed.status} ${listed.body}",
        );
      }
      final users = (listed.body['users'] as List).cast<Map<String, dynamic>>();
      for (final user in users) {
        if ((user['email'] as String?)?.toLowerCase() == email.toLowerCase()) {
          return user['id'] as String;
        }
      }
      if (users.length < 200) return null;
    }
  }

  Future<({int status, Map<String, dynamic> body})> _send(
    String method,
    String path,
    Map<String, dynamic>? json,
  ) async {
    final request = await _client.openUrl(method, url.resolve(path));
    request.headers
      ..set('Authorization', 'Bearer $serviceKey')
      ..set('apikey', serviceKey)
      ..contentType = ContentType.json;
    if (json != null) request.write(jsonEncode(json));
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    final body = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
    return (
      status: response.statusCode,
      body: body is Map<String, dynamic> ? body : {'body': body},
    );
  }

  void close() => _client.close();
}
