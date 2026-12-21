/// A named HTTPS origin set by the build configuration, with the default port.
bool isNamedHttpsOrigin(Uri origin) =>
    origin.scheme == 'https' &&
    origin.userInfo.isEmpty &&
    !origin.hasPort &&
    origin.path.isEmpty &&
    !origin.hasQuery &&
    !origin.hasFragment &&
    origin.host.length <= 253 &&
    _dnsHost.hasMatch(origin.host);

final _dnsHost = RegExp(
  r'^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+'
  r'[a-z](?:[a-z0-9-]{0,61}[a-z0-9])?$',
);
