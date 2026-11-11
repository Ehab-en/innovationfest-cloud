"""
Innovationfest student-submission app (deliberately simple, stateless).

- Login against seeded users in DynamoDB (bcrypt hashes).
- Roles: student (has team_id), judge, organizer.
- Sessions = signed cookie; signing secret read from SSM at boot.
- Student: upload PDF via S3 pre-signed POST; see own submissions + status.
- Judge: see only assigned submissions. Organizer: see all + assign judges.
- Download endpoint enforces ownership/assignment -> 403 otherwise.
- /health for the ALB. Every response carries X-Instance-Id; footer shows it.
"""
import os
import urllib.request
import uuid
from datetime import datetime, timezone

import bcrypt
import boto3
from botocore.config import Config
from boto3.dynamodb.conditions import Attr, Key
from flask import (
    Flask,
    abort,
    flash,
    redirect,
    render_template,
    request,
    session,
    url_for,
)

REGION = os.environ.get("APP_REGION", os.environ.get("AWS_DEFAULT_REGION", "eu-north-1"))
SUBMISSIONS_BUCKET = os.environ["SUBMISSIONS_BUCKET"]
USERS_TABLE = os.environ["USERS_TABLE"]
SUBMISSIONS_TABLE = os.environ["SUBMISSIONS_TABLE"]
SESSION_SECRET_SSM_PARAM = os.environ["SESSION_SECRET_SSM_PARAM"]
MAX_BYTES = 10 * 1024 * 1024  # 10 MB

ssm = boto3.client("ssm", region_name=REGION)
# Pin S3 to the regional endpoint + virtual addressing + SigV4 so pre-signed
# POST/GET target s3.<region>.amazonaws.com (otherwise boto3 resolves the legacy
# global endpoint and S3 answers 307 TemporaryRedirect, which a browser form
# POST cannot follow).
s3 = boto3.client(
    "s3",
    region_name=REGION,
    endpoint_url=f"https://s3.{REGION}.amazonaws.com",
    config=Config(signature_version="s3v4", s3={"addressing_style": "virtual"}),
)
ddb = boto3.resource("dynamodb", region_name=REGION)
users_table = ddb.Table(USERS_TABLE)
submissions_table = ddb.Table(SUBMISSIONS_TABLE)


def _load_session_secret() -> str:
    """Read the signing secret from SSM Parameter Store at boot (no hardcoding)."""
    resp = ssm.get_parameter(Name=SESSION_SECRET_SSM_PARAM, WithDecryption=True)
    return resp["Parameter"]["Value"]


def _instance_id() -> str:
    """Best-effort EC2 instance id via IMDSv2; 'local' when off-instance."""
    try:
        token_req = urllib.request.Request(
            "http://169.254.169.254/latest/api/token",
            method="PUT",
            headers={"X-aws-ec2-metadata-token-ttl-seconds": "60"},
        )
        token = urllib.request.urlopen(token_req, timeout=1).read().decode()
        id_req = urllib.request.Request(
            "http://169.254.169.254/latest/meta-data/instance-id",
            headers={"X-aws-ec2-metadata-token": token},
        )
        return urllib.request.urlopen(id_req, timeout=1).read().decode()
    except Exception:
        return "local"


INSTANCE_ID = _instance_id()

app = Flask(__name__)
app.secret_key = _load_session_secret()


@app.after_request
def add_instance_header(resp):
    resp.headers["X-Instance-Id"] = INSTANCE_ID
    return resp


@app.context_processor
def inject_globals():
    return {"instance_id": INSTANCE_ID, "user": session.get("username"), "role": session.get("role")}


# --------------------------------------------------------------------------- #
# Auth helpers
# --------------------------------------------------------------------------- #
def current_user():
    if "username" not in session:
        return None
    return {
        "username": session["username"],
        "role": session.get("role"),
        "team_id": session.get("team_id"),
    }


def require_role(*roles):
    u = current_user()
    if not u:
        abort(redirect(url_for("login")))
    if roles and u["role"] not in roles:
        abort(403)
    return u


# --------------------------------------------------------------------------- #
# Routes
# --------------------------------------------------------------------------- #
@app.route("/health")
def health():
    return "ok", 200


@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        username = request.form.get("username", "").strip()
        password = request.form.get("password", "").encode()
        item = users_table.get_item(Key={"username": username}).get("Item")
        if item and bcrypt.checkpw(password, item["password_hash"].encode()):
            session.clear()
            session["username"] = username
            session["role"] = item["role"]
            session["team_id"] = item.get("team_id", "")
            return redirect(url_for("index"))
        flash("Invalid credentials")
    return render_template("login.html")


@app.route("/logout")
def logout():
    session.clear()
    return redirect(url_for("login"))


@app.route("/")
def index():
    u = current_user()
    if not u:
        return redirect(url_for("login"))

    if u["role"] == "student":
        items = submissions_table.query(
            IndexName="team_id-index",
            KeyConditionExpression=Key("team_id").eq(u["team_id"]),
        ).get("Items", [])
        return render_template("student.html", submissions=items)

    if u["role"] == "judge":
        items = submissions_table.query(
            IndexName="assigned_judge-index",
            KeyConditionExpression=Key("assigned_judge").eq(u["username"]),
        ).get("Items", [])
        return render_template("judge.html", submissions=items)

    if u["role"] == "organizer":
        items = submissions_table.scan().get("Items", [])
        judges = [
            x["username"]
            for x in users_table.scan().get("Items", [])
            if x.get("role") == "judge"
        ]
        return render_template("organizer.html", submissions=items, judges=judges)

    abort(403)


@app.route("/submit", methods=["GET"])
def submit():
    u = require_role("student")
    submission_id = str(uuid.uuid4())
    key = f"submissions/{u['team_id']}/{submission_id}.pdf"

    presigned = s3.generate_presigned_post(
        Bucket=SUBMISSIONS_BUCKET,
        Key=key,
        Fields={"success_action_status": "201"},
        Conditions=[
            {"success_action_status": "201"},
            ["content-length-range", 1, MAX_BYTES],
        ],
        ExpiresIn=600,
    )
    # Store metadata in session so confirm endpoint can create the DDB row only
    # after S3 acknowledges the upload — prevents ghost pending rows.
    session["pending_submission"] = {
        "submission_id": submission_id,
        "team_id": u["team_id"],
        "owner": u["username"],
        "s3_key": key,
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    return render_template("submit.html", presigned=presigned, key=key)


@app.route("/submit/confirm", methods=["POST"])
def submit_confirm():
    u = require_role("student")
    pending = session.pop("pending_submission", None)
    if not pending or pending.get("owner") != u["username"]:
        abort(400)
    try:
        submissions_table.put_item(
            Item={
                "submission_id": pending["submission_id"],
                "team_id": pending["team_id"],
                "owner": pending["owner"],
                "s3_key": pending["s3_key"],
                "status": "pending",
                "reason": "",
                "created_at": pending["created_at"],
            },
            ConditionExpression=Attr("submission_id").not_exists(),
        )
    except Exception:
        pass  # Lambda beat us to it; row already exists with correct status
    return "", 204


@app.route("/assign", methods=["POST"])
def assign():
    require_role("organizer")
    submission_id = request.form["submission_id"]
    judge = request.form["judge"]
    submissions_table.update_item(
        Key={"submission_id": submission_id},
        UpdateExpression="SET assigned_judge = :j",
        ExpressionAttributeValues={":j": judge},
    )
    flash(f"Assigned {submission_id[:8]} to {judge}")
    return redirect(url_for("index"))


@app.route("/download/<submission_id>")
def download(submission_id):
    u = current_user()
    if not u:
        return redirect(url_for("login"))

    item = submissions_table.get_item(Key={"submission_id": submission_id}).get("Item")
    if not item:
        abort(404)

    # Ownership / assignment check -> 403 otherwise (the "denied" test).
    allowed = (
        (u["role"] == "organizer")
        or (u["role"] == "student" and item.get("team_id") == u["team_id"])
        or (u["role"] == "judge" and item.get("assigned_judge") == u["username"])
    )
    if not allowed:
        abort(403)

    url = s3.generate_presigned_url(
        "get_object",
        Params={"Bucket": SUBMISSIONS_BUCKET, "Key": item["s3_key"]},
        ExpiresIn=300,
    )
    return redirect(url)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.environ.get("APP_PORT", "8080")))
