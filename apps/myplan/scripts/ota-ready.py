#!/usr/bin/env python3
"""Tell phones that a new OTA is ready with one silent push, as myGKBJ and myPastoral do.

ship.sh runs this after an OTA goes live. The push shows nothing. The phone downloads the
update in the background and starts it at the next safe opening. Only phones that turned on
file receipts have a push address. The others find the update when myPlan opens.
"""
import json
import sqlite3
import sys
from urllib.request import Request, urlopen

EXPO = "https://exp.host/--/api/v2/push/send"
# iOS treats a push without an alert, sound or badge as a background push.
SILENT = {"data": {"type": "ota_ready"}, "_contentAvailable": True, "priority": "normal"}


def addresses(path):
    db = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    # Browsers have an auth key. They load a new Web version without a push.
    return [row[0] for row in db.execute("SELECT endpoint FROM plan_push_devices WHERE auth IS NULL")]


def main(path):
    phones = addresses(path)
    sent = 0
    for start in range(0, len(phones), 100):
        batch = [{"to": phone, **SILENT} for phone in phones[start:start + 100]]
        request = Request(EXPO, json.dumps(batch).encode(), {"Content-Type": "application/json"})
        with urlopen(request, timeout=15) as reply:
            sent += sum(ticket.get("status") == "ok" for ticket in json.load(reply)["data"])
    print(f"Update push accepted for {sent} of {len(phones)} phones")


if __name__ == "__main__":
    main(sys.argv[1])
