#!/usr/bin/env python3
"""Check a public Mac mini AX origin before building a staging release candidate."""

import argparse
import base64
from functools import partial
import ipaddress
import json
import os
from pathlib import Path
import re
import socket
import subprocess
import tempfile
from urllib.parse import urlsplit


_DNS_NAME = re.compile(
    r"(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+"
    r"[a-z](?:[a-z0-9-]{0,61}[a-z0-9])?$", re.ASCII
)
_REVISION = re.compile(r"[a-f0-9]{40}")
_RELEASE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,100}")
_OPERATING_AUTH = "https://xzcvgxnhospcedeebnsf.supabase.co"
_OPERATING_WEB = "https://timefit-omega.vercel.app"
_MAX_BODY = 16_384
_PUBLIC_DEFINES = {
    "TIMEFIT_AX_AUTHENTICATED_CHAT",
    "TIMEFIT_AX_CHAT_ORIGIN",
    "TIMEFIT_AX_MODEL_PROVIDER",
    "TIMEFIT_AX_SAAS_ORIGIN",
    "TIMEFIT_AX_STAGING_USE_PRODUCTION_AUTH",
    "TIMEFIT_SUPABASE_PUBLISHABLE_KEY",
    "TIMEFIT_SUPABASE_URL",
    "TIMEFIT_AX_LOCAL_QA",
    "TIMEFIT_AX_STAGING_CHAT_ONLY",
    "TIMEFIT_AX_USE_DIRECTORY",
}


class PreflightError(Exception):
    pass


def https_host(origin):
    if not isinstance(origin, str):
        raise PreflightError("Supply a complete HTTPS origin using its DNS hostname.")
    url = urlsplit(origin)
    host = url.hostname or ""
    if len(host) > 253 or not _DNS_NAME.fullmatch(host) or origin != f"https://{host}":
        raise PreflightError("Use an exact HTTPS hostname on port 443 without a path or query.")
    return host


def public_addresses(host, resolver=socket.getaddrinfo):
    try:
        answers = resolver(host, 443, type=socket.SOCK_STREAM)
    except socket.gaierror:
        raise PreflightError("The AX hostname could not be resolved.") from None
    addresses = tuple(dict.fromkeys(answer[4][0] for answer in answers))
    if not addresses:
        raise PreflightError("The AX hostname has no DNS address.")
    for address in map(ipaddress.ip_address, addresses):
        if not address.is_global or address.is_multicast:
            raise PreflightError("The AX hostname resolves to a non-public address.")
    return addresses


def ax_request(hostname, addresses, path, *, method="GET", body=None, headers=None):
    # Keep the hostname for SNI while using the already-checked DNS answers.
    resolve = ",".join(f"[{a}]" if ":" in a else a for a in addresses)
    system_curl = "/usr/bin/curl" if Path("/usr/bin/curl").is_file() else "curl"
    environment = {
        key: value for key, value in os.environ.items()
        if key not in {"CURL_CA_BUNDLE", "SSL_CERT_FILE", "SSL_CERT_DIR"}
    }
    with tempfile.TemporaryDirectory(prefix="timefit-ax-http-") as directory:
        output = Path(directory) / "body"
        response_headers = Path(directory) / "headers"
        command = [
            system_curl, "--disable", "--silent", "--show-error", "--noproxy", "*",
            "--proto", "=https", "--http1.1", "--connect-timeout", "5", "--max-time", "10",
            "--resolve", f"{hostname}:443:{resolve}", "--request", method,
            "--max-filesize", str(_MAX_BODY), "--output", str(output),
            "--dump-header", str(response_headers), "--write-out", "%{http_code}",
        ]
        for name, value in (headers or {}).items():
            command.extend(("--header", f"{name}: {value}"))
        if body is not None:
            command.extend(("--data-binary", "@-"))
        command.append(f"https://{hostname}{path}")
        result = subprocess.run(command, input=body, capture_output=True, env=environment, timeout=12)
        if result.returncode:
            raise PreflightError(f"Trusted HTTPS to {path} failed (curl exit {result.returncode}).")
        for line in response_headers.read_bytes().splitlines():
            name, _, value = line.lower().partition(b":")
            if name == b"cf-mitigated" and value.strip() == b"challenge":
                raise PreflightError(f"{path} was intercepted by a browser challenge.")
        with output.open("rb") as file:
            data = file.read(_MAX_BODY + 1)
        if len(data) > _MAX_BODY:
            raise PreflightError(f"{path} returned an unexpected response size.")
        return int(result.stdout), data


def json_response(data, path):
    try:
        value = json.loads(data)
    except (ValueError, UnicodeError):
        raise PreflightError(f"{path} did not return AX JSON.") from None
    if not isinstance(value, dict):
        raise PreflightError(f"{path} did not return AX JSON.")
    return value


def verify_contract(request, revision, release):
    status, data = request("/healthz")
    if status != 200 or json_response(data, "/healthz").get("status") != "ok":
        raise PreflightError(f"AX health check failed with HTTP {status}.")

    status, data = request("/version")
    if status != 200:
        raise PreflightError(f"AX version check failed with HTTP {status}.")
    version = json_response(data, "/version")
    if (
        version.get("sourceCommit") != revision
        or version.get("releaseId") != release
        or version.get("modelMode") != "openai-api"
        or version.get("productionReady") is not True
    ):
        raise PreflightError("The public endpoint did not return the expected ready AX release.")

    for _ in range(3):
        status, data = request("/readyz")
        if status != 200:
            raise PreflightError(f"AX readiness check failed with HTTP {status}.")
        readiness = json_response(data, "/readyz")
        if readiness.get("status") != "ready" or readiness.get("productionReady") is not True:
            raise PreflightError("AX did not report its dependencies ready.")

    status, data = request(
        "/v1/ws-tickets",
        method="POST",
        body=json.dumps({
            "tenantId": "11111111-1111-4111-8111-111111111111",
            "conversationId": "22222222-2222-4222-8222-222222222222",
        }).encode(),
        headers={"Content-Type": "application/json"},
    )
    if status != 401 or json_response(data, "/v1/ws-tickets").get("code") != "authentication_required":
        raise PreflightError(f"AX anonymous ticket rejection was unexpected (HTTP {status}).")

    status, _ = request(
        "/v1/chat/ws",
        headers={
            "Connection": "Upgrade", "Upgrade": "websocket",
            "Sec-WebSocket-Version": "13",
            "Sec-WebSocket-Key": base64.b64encode(os.urandom(16)).decode("ascii"),
        },
    )
    if status != 403:
        raise PreflightError(f"AX ticketless WebSocket rejection was unexpected (HTTP {status}).")


def flag(value, expected):
    return value is expected or value == str(expected).lower()


def read_defines(path, origin):
    try:
        defines = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError, UnicodeError):
        raise PreflightError("Read the staging build configuration from a valid JSON file.") from None
    if not isinstance(defines, dict) or defines.keys() - _PUBLIC_DEFINES:
        raise PreflightError("The staging build file accepts only the public client settings.")
    if defines.get("TIMEFIT_AX_CHAT_ORIGIN") != origin:
        raise PreflightError("The mobile build must use the exact origin that was verified.")
    if not flag(defines.get("TIMEFIT_AX_AUTHENTICATED_CHAT"), True):
        raise PreflightError("Enable authenticated AX chat for the staging candidate.")
    for key in ("TIMEFIT_AX_LOCAL_QA", "TIMEFIT_AX_STAGING_CHAT_ONLY", "TIMEFIT_AX_USE_DIRECTORY"):
        if not flag(defines.get(key, False), False):
            raise PreflightError(f"Set {key}=false for the public staging candidate.")
    if defines.get("TIMEFIT_AX_MODEL_PROVIDER", "openai-api") != "openai-api":
        raise PreflightError("Use the OpenAI API server transport.")

    auth = defines.get("TIMEFIT_SUPABASE_URL")
    https_host(auth)
    if not flag(defines.get("TIMEFIT_AX_STAGING_USE_PRODUCTION_AUTH", False), auth == _OPERATING_AUTH):
        raise PreflightError("Match the shared Auth setting to the configured Supabase project.")
    key = defines.get("TIMEFIT_SUPABASE_PUBLISHABLE_KEY", "")
    if not isinstance(key, str) or not re.fullmatch(r"sb_publishable_[!-~]{15,497}", key):
        raise PreflightError("The mobile build requires a Supabase publishable key.")
    web = defines.get("TIMEFIT_AX_SAAS_ORIGIN")
    https_host(web)
    if web in (_OPERATING_WEB, _OPERATING_AUTH):
        raise PreflightError("Use the approved QA TimeFit web origin for public staging acceptance.")
    return defines


def build_staging(defines):
    repository = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="timefit-ax-public-staging-") as directory:
        build_file = Path(directory) / "defines.json"
        build_file.write_text(json.dumps(defines), encoding="utf-8")
        arguments = [
            "--release", "--flavor", "staging", "--target", "lib/main_staging.dart",
            f"--dart-define-from-file={build_file}",
        ]
        subprocess.run(["flutter", "build", "appbundle", *arguments], cwd=repository, check=True)
        subprocess.run(["flutter", "build", "ios", "--no-codesign", *arguments],
                       cwd=repository, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--origin", required=True)
    parser.add_argument("--revision", required=True)
    parser.add_argument("--release", required=True)
    parser.add_argument("--defines", type=Path)
    parser.add_argument("--build-staging", action="store_true",
                        help="Build the Android AAB and unsigned iOS staging app after verification.")
    args = parser.parse_args()
    if not _REVISION.fullmatch(args.revision) or not _RELEASE.fullmatch(args.release):
        parser.error("Use the Mac mini release ID and its full lowercase Git revision.")
    if args.build_staging and args.defines is None:
        parser.error("--build-staging requires a client --defines JSON file.")

    try:
        hostname = https_host(args.origin)
        defines = read_defines(args.defines, args.origin) if args.defines else None
        addresses = public_addresses(hostname)
        if defines is not None:
            for key in ("TIMEFIT_SUPABASE_URL", "TIMEFIT_AX_SAAS_ORIGIN"):
                try:
                    public_addresses(https_host(defines[key]))
                except (OSError, PreflightError):
                    raise PreflightError(f"{key} must resolve publicly for this staging build.") from None
        request = partial(ax_request, hostname, addresses)
        verify_contract(request, args.revision, args.release)
        print(f"Verified {args.origin}: TLS, health/version, 3 readiness checks, ticket 401 and WSS 403.")
        print("Signed-device acceptance still requires real login, WSS 101 and a rendered response.")
        if args.build_staging:
            build_staging(defines)
    except PreflightError as error:
        parser.exit(1, f"AX public release check failed: {error}\n")
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        parser.exit(1, f"AX public release check failed: {type(error).__name__}.\n")


if __name__ == "__main__":
    main()
