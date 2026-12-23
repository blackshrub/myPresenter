import 'dart:convert';

import 'package:http/http.dart' as http;

/// The gateway owns the HttpOnly cookie. Never copy it or a booth passcode into web storage.
/// A network error is not evidence of a revoked session.
Future<({bool authenticated, bool transferred})?> resumeBrowser() async {
  try {
    final response = await http.post(Uri.base.resolve('/access/resume')).timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) return null;
    final body = jsonDecode(response.body);
    if (body is! Map || body['authenticated'] is! bool) return null;
    return (authenticated: body['authenticated'] == true, transferred: body['transferred'] == true);
  } on Exception {
    return null;
  }
}
