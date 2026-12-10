"""
Meridian Systems -- the CI/CD pipeline dashboard, God capstone of
Domain Zero Directory. Logs in against the real AD DC via a plain
LDAP simple bind (no Kerberos needed for this box's own chain), then
lets an authenticated user trigger the "nightly-build" job with a
"target" parameter that's meant to be a hostname for a connectivity
check -- but is never sanitized before being forwarded to the actual
CI runner container, which executes it with shell=True. That runner
container has /var/run/docker.sock mounted into it, so the resulting
RCE is a real path to a full container escape, not just command
execution inside one disposable box.
"""
import os

import requests
from flask import Flask, jsonify, redirect, render_template, request, session
from ldap3 import ALL, Connection, Server, Tls
import ssl

from generate_flags import flag_for

SECRET = os.environ["CTF_SECRET"]
BASE_DN = "DC=domainzero,DC=local"
AD_HOST = "ad-dc"
RUNNER_URL = "http://ci-runner:9090/run"

app = Flask(__name__)
app.secret_key = "meridian-ci-dashboard-session"  # not a per-team secret -- just a web session, no cross-team concern


def flag(n):
    return flag_for(SECRET, n)


@app.route("/")
def index():
    return render_template("index.html", flag1=flag(1))


@app.route("/docs")
def docs():
    return render_template("docs.html", flag2=flag(2))


@app.route("/api/login", methods=["POST"])
def login():
    data = request.get_json(silent=True) or {}
    username = data.get("username", "")
    password = data.get("password", "")
    if not username or not password:
        return jsonify({"error": "username and password required"}), 400
    dn = f"CN={username},CN=Users,{BASE_DN}"
    # Samba's own default LDAP server policy ("ldap server require
    # strong auth") rejects a plain-LDAP simple bind outright -- same
    # requirement this box's own AD boxes already hit, use LDAPS.
    tls = Tls(validate=ssl.CERT_NONE)
    server = Server(AD_HOST, port=636, use_ssl=True, tls=tls, get_info=ALL)
    try:
        conn = Connection(server, user=dn, password=password, auto_bind=True)
    except Exception:
        return jsonify({"error": "invalid credentials"}), 401
    conn.unbind()
    session["user"] = username
    return jsonify({"ok": True, "user": username})


def _require_login():
    return "user" in session


@app.route("/jobs/nightly-build")
def nightly_build():
    if not _require_login():
        return jsonify({"error": "login required"}), 401
    return render_template("job.html", flag5=flag(5))


@app.route("/jobs/nightly-build/run", methods=["POST"])
def nightly_build_run():
    if not _require_login():
        return jsonify({"error": "login required"}), 401
    target = request.form.get("target") or (request.get_json(silent=True) or {}).get("target", "")
    # INTENTIONALLY VULNERABLE: "target" is meant to be a plain hostname
    # for a ping check, but it's string-interpolated directly into the
    # shell command forwarded to the runner -- never sanitized/escaped.
    cmd = f"ping -c 1 {target}"
    try:
        resp = requests.post(RUNNER_URL, json={"cmd": cmd}, timeout=20)
        return jsonify(resp.json())
    except Exception as e:
        return jsonify({"error": str(e)}), 502


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8080)
