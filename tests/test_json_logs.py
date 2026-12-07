"""Request logs are JSON lines, and a 5xx is logged with status 500 (what the
log-based metric in terraform/monitoring.tf counts)."""
import json
import logging

from fastapi.testclient import TestClient

import api.main as api_main
from cloud.log import JsonFormatter


def test_server_error_is_logged_as_json(caplog):
    """The public /debug/fail demo route was removed, so this test adds a
    failing route of its own for the length of the test."""
    path = "/_test/fail"

    def fail():
        raise RuntimeError("controlled failure for the logging test")

    api_main.app.add_api_route(path, fail, methods=["GET"])
    try:
        client = TestClient(api_main.app, raise_server_exceptions=False)
        with caplog.at_level(logging.INFO, logger="app"):
            assert client.get(path).status_code == 500
        entry = json.loads(JsonFormatter().format(caplog.records[-1]))
        assert entry["severity"] == "ERROR" and entry["status"] == 500 and entry["path"] == path
        assert "version" in client.get("/health").json()
    finally:
        api_main.app.router.routes[:] = [
            r for r in api_main.app.router.routes if getattr(r, "path", None) != path]
