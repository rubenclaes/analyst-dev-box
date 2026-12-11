#!/usr/bin/env bash
# Starts the fake Pulsar cluster (namespace acme/events), then a login zsh in ~/demo, or the given command.
export PULSAR_ADMIN_URL=http://127.0.0.1:8080 PULSAR_TOKEN=try-token   # a fake cluster, not a real token
python3 ~/dataden/tests/pulsar_mock.py 8080 "$PULSAR_TOKEN" >/dev/null 2>&1 &
for _ in $(seq 50); do curl -s http://127.0.0.1:8080 >/dev/null && break; sleep 0.1; done
cd ~/demo || exit 1
if (($#)); then exec "$@"; else exec zsh -l; fi
