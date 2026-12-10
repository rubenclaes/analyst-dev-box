"""Peek at messages on a Pulsar topic, read-only.

Uses a Pulsar *reader*, so it doesn't create a subscription and never acknowledges
or removes messages. It's safe to run against shared topics.

Usage:
    uv run scripts/read_pulsar.py              # first 10 messages
    uv run scripts/read_pulsar.py 100 data/messages.csv

Settings come from .env: PULSAR_URL, PULSAR_TOPIC, optional PULSAR_TOKEN.
"""

import csv
import logging
import os
import sys
from datetime import UTC, datetime

import pulsar
from dotenv import load_dotenv


def setting(name: str) -> str:
    value = os.getenv(name)
    if not value:
        sys.exit(f"{name} is not set. Fill it in your .env file (see .env.example).")
    return value


def quiet_logger() -> logging.Logger:
    # The Pulsar client logs every connection attempt; errors are reported by this script instead.
    # Set PULSAR_DEBUG=1 to see them.
    logger = logging.getLogger("pulsar")
    logger.setLevel(logging.DEBUG if os.getenv("PULSAR_DEBUG") else logging.CRITICAL)
    return logger


def read_messages(limit: int) -> list[dict]:
    url, topic, token = setting("PULSAR_URL"), setting("PULSAR_TOPIC"), os.getenv("PULSAR_TOKEN")
    client = pulsar.Client(
        url,
        authentication=pulsar.AuthenticationToken(token) if token else None,
        operation_timeout_seconds=10,
        logger=quiet_logger(),
    )
    rows = []
    try:
        reader = client.create_reader(topic, pulsar.MessageId.earliest)
        while len(rows) < limit and reader.has_message_available():
            msg = reader.read_next(timeout_millis=5000)
            published = datetime.fromtimestamp(msg.publish_timestamp() / 1000, tz=UTC)
            rows.append(
                {
                    "published_utc": published.isoformat(),
                    "key": msg.partition_key(),
                    "data": msg.data().decode("utf-8", errors="replace"),
                }
            )
    except Exception as err:  # noqa: BLE001 - pulsar raises several types; all mean "couldn't read"
        sys.exit(
            f"Could not read {topic} from {url}: {err}\n"
            "Check PULSAR_URL / PULSAR_TOPIC / PULSAR_TOKEN in .env, and that you're on the VPN."
        )
    finally:
        client.close()
    return rows


def main() -> None:
    load_dotenv()
    limit = int(sys.argv[1]) if len(sys.argv) > 1 else 10
    out_path = sys.argv[2] if len(sys.argv) > 2 else None

    rows = read_messages(limit)

    if out_path:
        with open(out_path, "w", newline="") as f:
            writer = csv.DictWriter(f, fieldnames=["published_utc", "key", "data"])
            writer.writeheader()
            writer.writerows(rows)
        print(f"Saved {len(rows)} messages to {out_path}")
    else:
        for row in rows:
            print(f"{row['published_utc']}  {row['key'] or '-'}  {row['data']}")
        print(f"\n{len(rows)} messages")


if __name__ == "__main__":
    main()
