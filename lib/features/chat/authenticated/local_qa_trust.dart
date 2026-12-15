import 'dart:convert';
import 'dart:io';
import 'dart:math';

SecurityContext createLocalQaTrust(String certificate) {
  if (certificate.isEmpty || certificate.length > 16384) {
    throw const FormatException('authenticated_chat_local_qa_ca_invalid');
  }
  final der = base64Decode(certificate);
  if (Platform.isIOS) {
    try {
      // The native iOS trust backend uses a single DER certificate.
      return SecurityContext(withTrustedRoots: false)
        ..setTrustedCertificatesBytes(der);
    } on TlsException {
      // Some simulator Dart builds use the PEM parser. Use a fresh context.
    }
  }

  final encoded = base64Encode(der);
  final pem = StringBuffer('-----BEGIN CERTIFICATE-----\n');
  for (var offset = 0; offset < encoded.length; offset += 64) {
    pem.writeln(encoded.substring(offset, min(offset + 64, encoded.length)));
  }
  pem.writeln('-----END CERTIFICATE-----');
  return SecurityContext(withTrustedRoots: false)
    ..setTrustedCertificatesBytes(ascii.encode(pem.toString()));
}
