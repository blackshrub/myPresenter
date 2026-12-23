"""Provision or revoke one store review sign-in on an existing myPlan gateway."""
import argparse
import json
import os
from pathlib import Path
import sqlite3
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "gateway"))
import plan_demo


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("create", "revoke"))
    parser.add_argument("store", choices=("apple", "google"))
    parser.add_argument("--database", type=Path, required=True)
    parser.add_argument("--church", required=True)
    parser.add_argument("--output", type=Path, help="New private file for the sign-in details")
    args = parser.parse_args()
    if (args.action == "create") != bool(args.output):
        parser.error("Specify --output only for creation. Protect the resulting file.")
    os.umask(0o077)
    db = sqlite3.connect(args.database.resolve(strict=True).as_uri() + "?mode=rw", uri=True)
    try:
        db.execute("PRAGMA foreign_keys=ON")
        with db:
            db.execute("BEGIN IMMEDIATE")
            if not db.execute("SELECT 1 FROM plan_access WHERE church=?", (args.church,)).fetchone():
                raise ValueError("Check the configured church on this gateway.")
            if args.action == "revoke":
                plan_demo.revoke(db, args.church, args.store)
            else:
                key = os.environ["MP_GATEWAY_KEY"].encode()
                access = plan_demo.provision(db, key, args.church, args.store)
                with args.output.open("x") as handle:
                    json.dump(access, handle)
                    handle.flush()
                    os.fsync(handle.fileno())
        print("Review account created." if args.output else "Review account revoked.")
    finally:
        db.close()


if __name__ == "__main__":
    main()
