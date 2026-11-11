"""
PDF submission validator.

Triggered by S3 ObjectCreated under submissions/. Validates:
  - key ends with .pdf
  - object size <= MAX_BYTES (10 MB)
  - first bytes are the %PDF magic number

Writes status (validated | rejected) + reason to the submissions DynamoDB
table, keyed by submission_id (the uuid in the object key:
submissions/{team_id}/{uuid}.pdf). Logs everything to CloudWatch.
"""
import os
import urllib.parse

import boto3

s3 = boto3.client("s3")
ddb = boto3.client("dynamodb")

TABLE = os.environ["SUBMISSIONS_TABLE"]
MAX_BYTES = int(os.environ.get("MAX_BYTES", "10485760"))


def _submission_id_from_key(key: str) -> str:
    # submissions/{team_id}/{uuid}.pdf  ->  {uuid}
    base = key.rsplit("/", 1)[-1]
    return base.rsplit(".", 1)[0]


def _set_status(submission_id: str, status: str, reason: str) -> None:
    # Guard with attribute_exists so a stale/missing row never gets silently
    # created with only status+reason fields (which would be invisible to the
    # team_id GSI query the student view uses).
    try:
        ddb.update_item(
            TableName=TABLE,
            Key={"submission_id": {"S": submission_id}},
            UpdateExpression="SET #s = :s, #r = :r",
            ExpressionAttributeNames={"#s": "status", "#r": "reason"},
            ExpressionAttributeValues={":s": {"S": status}, ":r": {"S": reason}},
            ConditionExpression="attribute_exists(submission_id)",
        )
    except ddb.exceptions.ConditionalCheckFailedException:
        print(f"WARNING: submission {submission_id} not found in DynamoDB; status={status} not recorded")


def handler(event, context):
    for record in event.get("Records", []):
        bucket = record["s3"]["bucket"]["name"]
        key = urllib.parse.unquote_plus(record["s3"]["object"]["key"])
        size = record["s3"]["object"].get("size", 0)
        submission_id = _submission_id_from_key(key)

        print(f"Validating s3://{bucket}/{key} size={size} id={submission_id}")

        status, reason = "validated", "ok"

        if not key.lower().endswith(".pdf"):
            status, reason = "rejected", "not a .pdf file"
        elif size > MAX_BYTES:
            status, reason = "rejected", f"file too large ({size} > {MAX_BYTES} bytes)"
        else:
            # Read the first 5 bytes and check the PDF magic number.
            head = s3.get_object(Bucket=bucket, Key=key, Range="bytes=0-4")
            magic = head["Body"].read(5)
            if not magic.startswith(b"%PDF"):
                status, reason = "rejected", "content is not a PDF (missing %PDF header)"

        print(f"Result id={submission_id} status={status} reason={reason}")
        _set_status(submission_id, status, reason)

    return {"ok": True}
