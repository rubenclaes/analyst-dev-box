"""Minimal fake Pulsar admin REST API (v2) for testing `dataden pulsar`.

Mirrors the behaviour of apache/pulsar's PersistentTopics endpoints that dataden uses:
- examinemessage returns the raw payload, metadata in X-Pulsar-* headers,
  412 when the topic has fewer messages, 405 on a partitioned topic name
- /partitions answers 404 for non-partitioned topics (newer brokers)
- token auth via "Authorization: Bearer <token>"
Usage: python3 tests/pulsar_mock.py PORT TOKEN
"""

import json
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs, unquote, urlparse

PORT, TOKEN = int(sys.argv[1]), sys.argv[2]
NS = "acme/events"

MESSAGES = {
    "customers": [
        (b'{"event":"CustomerCreated","id":101,"name":"Ada"}', "cust-101", {"source": "crm"}),
        (b'{"event":"CustomerUpdated","id":101,"email":"ada@example.com"}', "cust-101", {}),
        (b"plain text payload", "", {}),
    ],
    "orders-partition-0": [(b'{"event":"OrderPlaced","order":1}', "o-1", {})],
    "orders-partition-1": [(b'{"event":"OrderPlaced","order":2}', "o-2", {})],
    "empty": [],
}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def send(self, status, body=b"", headers=None, ctype="application/json"):
        if isinstance(body, (dict, list)):
            body = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.headers.get("Authorization") != f"Bearer {TOKEN}":
            return self.send(401, {"reason": "Authentication required"})
        url = urlparse(self.path)
        parts = [unquote(p) for p in url.path.split("/")]
        q = {k: v[0] for k, v in parse_qs(url.query).items()}
        # /admin/v2/persistent/{tenant}/{ns}[/...]
        if parts[1:4] != ["admin", "v2", "persistent"] or "/".join(parts[4:6]) != NS:
            return self.send(404, {"reason": "Namespace does not exist"})
        rest = parts[6:]
        base = f"persistent://{NS}/"
        if not rest:
            return self.send(200, [base + t for t in MESSAGES])
        if rest == ["partitioned"]:
            return self.send(200, [base + "orders"])
        topic, action = rest[0], rest[1] if len(rest) > 1 else ""
        if action == "partitions":
            if topic == "orders":
                return self.send(200, {"partitions": 2, "deleted": False})
            return self.send(404, {"reason": "Partitioned topic does not exist"})
        if action == "examinemessage":
            if topic == "orders":
                return self.send(405, {"reason": "Examine messages on a partitioned topic is not allowed"})
            if topic not in MESSAGES:
                return self.send(404, {"reason": "Topic not found"})
            msgs = MESSAGES[topic]
            pos = max(1, int(q.get("messagePosition", 1)))
            if pos > len(msgs):
                return self.send(412, {"reason": "Could not examine messages due to the total message is zero"})
            idx = pos - 1 if q.get("initialPosition") == "earliest" else len(msgs) - pos
            payload, key, props = msgs[idx]
            headers = {
                "X-Pulsar-Message-ID": f"10:{idx}",
                "X-Pulsar-publish-time": f"2026-12-10T09:0{idx}:00.000Z",
                "X-Pulsar-PROPERTY": json.dumps(props),
            }
            if key:
                headers["X-Pulsar-partition-key"] = key
            return self.send(200, payload, headers, ctype="application/octet-stream")
        if action == "stats" and topic in MESSAGES:
            return self.send(200, {
                "msgInCounter": len(MESSAGES[topic]), "storageSize": 2_621_440,
                "subscriptions": {"crm-sync": {"msgBacklog": 2, "type": "Shared", "consumers": [{}, {}]}},
            })
        if action == "partitioned-stats" and topic == "orders":
            return self.send(200, {"msgInCounter": 2, "storageSize": 512, "subscriptions": {}})
        return self.send(404, {"reason": "Not found"})


HTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
