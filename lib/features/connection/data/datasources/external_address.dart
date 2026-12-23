import 'dart:convert';
import 'dart:io';

/// The observed exit of this request, not proof of any other process's route.
class ExternalAddress {
  const ExternalAddress(this.ip, this.country, this.code);
  final String ip, country, code;
  String get flag =>
      String.fromCharCodes(code.codeUnits.map((n) => 0x1f1e6 + n - 65));

  static ExternalAddress parse(String body) {
    final data = jsonDecode(body);
    if (data is! Map || data['success'] != true) throw const FormatException();
    final ip = data['ip'],
        country = data['country'],
        code = data['country_code'];
    if (ip is! String ||
        InternetAddress.tryParse(ip) == null ||
        country is! String ||
        country.trim().isEmpty ||
        country.length > 100 ||
        code is! String ||
        !RegExp(r'^[A-Z]{2}$').hasMatch(code)) {
      throw const FormatException();
    }
    return ExternalAddress(ip, country.trim(), code);
  }
}

/// One explicit request per click. Never fall back to a direct HTTP client.
class AddressLookup {
  HttpClient? _active;
  void cancel() {
    _active?.close(force: true);
    _active = null;
  }

  Future<ExternalAddress> check(int port, String language) async {
    cancel();
    final client = HttpClient()..findProxy = (_) => 'PROXY 127.0.0.1:$port';
    _active = client;
    try {
      return await _request(
        client,
        language,
      ).timeout(const Duration(seconds: 8));
    } finally {
      client.close(force: true);
      if (identical(_active, client)) _active = null;
    }
  }

  Future<ExternalAddress> _request(HttpClient client, String language) async {
    final uri = Uri.https('ipwho.is', '/', {
      'fields': 'success,ip,country,country_code',
      'lang': language,
    });
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    final response = await request.close();
    if (response.statusCode != 200) {
      throw const HttpException('IP lookup failed');
    }
    final bytes = <int>[];
    await for (final chunk in response) {
      if (bytes.length + chunk.length > 16384) throw const FormatException();
      bytes.addAll(chunk);
    }
    return ExternalAddress.parse(utf8.decode(bytes));
  }
}
