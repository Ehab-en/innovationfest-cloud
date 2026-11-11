#!/usr/bin/env python3
"""
Seed synthetic users (bcrypt-hashed passwords) into the users DynamoDB table.

Usage:
  # table name is read from terraform output by default; or pass --table
  export AWS_DEFAULT_REGION=eu-north-1
  python3 scripts/seed_users.py
  python3 scripts/seed_users.py --table innovationfest-users --region eu-north-1

Roles: student (has team_id), judge, organizer.
Prints the credential list so you can log in during the demo.
"""
import argparse
import subprocess
import sys

import bcrypt
import boto3

# username, password, role, team_id
SEED = [
    ("organizer", "<DEMO_PASSWORD>", "organizer", ""),
    ("judge1", "<DEMO_PASSWORD>", "judge", ""),
    ("judge2", "<DEMO_PASSWORD>", "judge", ""),
    ("alice", "<DEMO_PASSWORD>", "student", "team-alpha"),
    ("bob", "<DEMO_PASSWORD>", "student", "team-alpha"),
    ("carol", "<DEMO_PASSWORD>", "student", "team-beta"),
    ("dave", "<DEMO_PASSWORD>", "student", "team-beta"),
]


def tf_output(name: str) -> str:
    try:
        return subprocess.check_output(
            ["terraform", "-chdir=terraform", "output", "-raw", name],
            text=True,
        ).strip()
    except Exception:
        return ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--table", default="")
    ap.add_argument("--region", default="")
    args = ap.parse_args()

    table_name = args.table or tf_output("users_table")
    region = args.region or tf_output("region") or "eu-north-1"
    if not table_name:
        sys.exit("Could not determine users table. Pass --table or run from repo root after apply.")

    table = boto3.resource("dynamodb", region_name=region).Table(table_name)

    print(f"Seeding {len(SEED)} users into {table_name} ({region})\n")
    print(f"{'username':<12}{'password':<18}{'role':<12}{'team_id'}")
    print("-" * 54)
    for username, password, role, team_id in SEED:
        pw_hash = bcrypt.hashpw(password.encode(), bcrypt.gensalt()).decode()
        item = {"username": username, "password_hash": pw_hash, "role": role}
        if team_id:
            item["team_id"] = team_id
        table.put_item(Item=item)
        print(f"{username:<12}{password:<18}{role:<12}{team_id}")

    print("\nDone.")


if __name__ == "__main__":
    main()
