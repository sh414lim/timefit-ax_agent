#!/usr/bin/env python3
"""Validate the public client inputs before archiving the iOS production app."""

import base64
import binascii
import re
import sys
from urllib.parse import urlsplit


PRODUCTION_AUTH = "https://xzcvgxnhospcedeebnsf.supabase.co"
PRODUCTION_WEB = "https://timefit-omega.vercel.app"
MAC_MINI_PRODUCTION = "https://macmini.tailc4937a.ts.net:8443"
OTHER_ORIGINS = {
    PRODUCTION_AUTH,
    PRODUCTION_WEB,
    "https://macmini.tailc4937a.ts.net",
    "https://timefit-ax-qa.tailc4937a.ts.net",
}
DNS_HOST = re.compile(
    r"(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+"
    r"[a-z](?:[a-z0-9-]{0,61}[a-z0-9])?"
)


def read_defines(encoded):
    defines = {}
    for entry in encoded.split(","):
        decoded = base64.b64decode(entry, validate=True).decode()
        key, delimiter, value = decoded.partition("=")
        if not key or not delimiter or key in defines:
            raise ValueError("Malformed or duplicate Dart define")
        defines[key] = value
    return defines


def validate(defines):
    if defines.get("TIMEFIT_AX_AUTHENTICATED_CHAT") != "true":
        raise ValueError("Enable authenticated chat")
    if defines.get("TIMEFIT_SUPABASE_URL") != PRODUCTION_AUTH:
        raise ValueError("Use the approved Supabase Auth origin")
    if not re.fullmatch(
        r"sb_publishable_\S{15,497}", defines.get("TIMEFIT_SUPABASE_PUBLISHABLE_KEY", "")
    ):
        raise ValueError("Provide a client publishable key")

    for name in (
        "TIMEFIT_AX_LOCAL_QA",
        "TIMEFIT_AX_STAGING_USE_PRODUCTION_AUTH",
        "TIMEFIT_AX_STAGING_CHAT_ONLY",
        "TIMEFIT_AX_USE_DIRECTORY",
    ):
        if defines.get(name, "false") != "false":
            raise ValueError("Disable QA overrides and directory discovery")
    if defines.get("TIMEFIT_AX_LOCAL_QA_CA_DER") or defines.get(
        "TIMEFIT_AX_STAGING_AX_CA_DER"
    ):
        raise ValueError("Use public certificate trust")
    if defines.get("TIMEFIT_AX_MODEL_PROVIDER", "openai-api") != "openai-api":
        raise ValueError("Use the production model provider")
    if defines.get("TIMEFIT_AX_SAAS_ORIGIN", "") not in ("", PRODUCTION_WEB):
        raise ValueError("Use the approved TimeFit web origin")

    origin = defines.get("TIMEFIT_AX_CHAT_ORIGIN", "")
    hostname = urlsplit(origin).hostname or ""
    if (
        origin not in (f"https://{hostname}", MAC_MINI_PRODUCTION)
        or len(hostname) > 253
        or not DNS_HOST.fullmatch(hostname)
        or hostname.endswith((".internal", ".local"))
        or origin in OTHER_ORIGINS
    ):
        raise ValueError("Provide the approved public AX HTTPS origin")


if __name__ == "__main__":
    try:
        validate(read_defines(sys.stdin.read().strip()))
    except (ValueError, binascii.Error, UnicodeError):
        sys.exit(
            "error: Invalid iOS production client settings. "
            "Check Auth, the AX origin and the QA overrides."
        )
