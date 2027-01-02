import base64
import json
from pathlib import Path
import socket
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import verify_ax_public_release as ax


ORIGIN = "https://ax-qa.example.com"
REVISION = "a" * 40
RELEASE = "mac-mini-ax-qa"


class PublicAxReleaseTests(unittest.TestCase):
    def test_dns_rejects_a_tailnet_answer_even_when_a_public_answer_exists(self):
        resolver = Mock(return_value=[
            (socket.AF_INET, socket.SOCK_STREAM, 6, "", ("1.1.1.1", 443)),
            (socket.AF_INET, socket.SOCK_STREAM, 6, "", ("100.68.169.64", 443)),
        ])
        with self.assertRaisesRegex(ax.PreflightError, "non-public"):
            ax.public_addresses("macmini.tail.example", resolver)

    def test_tls_uses_the_original_hostname_with_a_verified_public_address(self):
        def system_curl(command, **kwargs):
            self.assertEqual(command[1], "--disable")
            self.assertEqual(command[command.index("--resolve") + 1], "ax-qa.example.com:443:1.1.1.1")
            self.assertEqual(command[-1], f"{ORIGIN}/healthz")
            self.assertNotIn("--insecure", command)
            self.assertNotIn("--cacert", command)
            self.assertNotIn("SSL_CERT_FILE", kwargs["env"])
            Path(command[command.index("--output") + 1]).write_bytes(b'{"status":"ok"}')
            Path(command[command.index("--dump-header") + 1]).write_bytes(b"HTTP/1.1 200 OK\r\n")
            return Mock(returncode=0, stdout=b"200")

        with patch.dict(ax.os.environ, {"SSL_CERT_FILE": "/private/qa-only.pem"}):
            with patch.object(ax.subprocess, "run", side_effect=system_curl):
                self.assertEqual(ax.ax_request("ax-qa.example.com", ("1.1.1.1",), "/healthz"),
                                 (200, b'{"status":"ok"}'))

    def test_checks_readiness_and_both_unauthenticated_routes(self):
        ready = {"status": "ready", "productionReady": True}
        replies = {
            "/healthz": (200, {"status": "ok"}),
            "/version": (200, dict(ready, sourceCommit=REVISION, releaseId=RELEASE,
                                   modelMode="openai-api")),
            "/readyz": (200, ready),
            "/v1/ws-tickets": (401, {"code": "authentication_required"}),
            "/v1/chat/ws": (403, {}),
        }
        seen = []

        def request(path, **settings):
            seen.append(path)
            if path == "/v1/ws-tickets":
                self.assertEqual(settings["method"], "POST")
                self.assertNotIn("Authorization", settings["headers"])
            if path == "/v1/chat/ws":
                self.assertEqual(settings["headers"]["Upgrade"], "websocket")
                self.assertEqual(len(base64.b64decode(settings["headers"]["Sec-WebSocket-Key"])), 16)
            status, value = replies[path]
            return status, json.dumps(value).encode()

        ax.verify_contract(request, REVISION, RELEASE)
        self.assertEqual(seen.count("/readyz"), 3)
        self.assertEqual(seen[-2:], ["/v1/ws-tickets", "/v1/chat/ws"])
        with self.assertRaisesRegex(ax.PreflightError, "expected ready AX release"):
            ax.verify_contract(request, REVISION, "a-different-deployment")
        replies["/v1/ws-tickets"] = (401, {"code": "gateway_login_required"})
        with self.assertRaisesRegex(ax.PreflightError, "ticket rejection"):
            ax.verify_contract(request, REVISION, RELEASE)

    def test_build_defines_must_match_the_probed_origin_and_have_no_qa_overrides(self):
        data = {
            "TIMEFIT_AX_CHAT_ORIGIN": ORIGIN,
            "TIMEFIT_AX_AUTHENTICATED_CHAT": True,
            "TIMEFIT_AX_SAAS_ORIGIN": "https://web-qa.example.com",
            "TIMEFIT_SUPABASE_URL": "https://project-qa.supabase.co",
            "TIMEFIT_SUPABASE_PUBLISHABLE_KEY": "sb_publishable_" + "example_not_a_secret",
        }
        with tempfile.TemporaryDirectory() as directory:
            file = Path(directory) / "defines.json"
            file.write_text(json.dumps(data), encoding="utf-8")
            self.assertEqual(ax.read_defines(file, ORIGIN), data)
            with self.assertRaisesRegex(ax.PreflightError, "exact origin"):
                ax.read_defines(file, "https://different.example.com")
            file.write_text(json.dumps(dict(data, TIMEFIT_AX_STAGING_AX_CA_DER="fixture")), encoding="utf-8")
            with self.assertRaisesRegex(ax.PreflightError, "only the public"):
                ax.read_defines(file, ORIGIN)
            file.write_text(json.dumps(dict(data, TIMEFIT_AX_STAGING_CHAT_ONLY=True)), encoding="utf-8")
            with self.assertRaisesRegex(ax.PreflightError, "TIMEFIT_AX_STAGING_CHAT_ONLY"):
                ax.read_defines(file, ORIGIN)


if __name__ == "__main__":
    unittest.main()
