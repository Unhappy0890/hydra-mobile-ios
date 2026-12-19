"""Sends the build on Google Play's internal testing track to production.

release-play.yml runs this. Nothing is built: production gets the same version
codes that internal testing has. Committing the edit is what sends it to
Google's review.
"""

import base64
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

PACKAGE = "gg.hydralauncher.mobile"
API = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}/edits"
TOKEN_URL = "https://oauth2.googleapis.com/token"
SCOPE = "https://www.googleapis.com/auth/androidpublisher"

REQUEST_TIMEOUT_SECONDS = 60
TOKEN_LIFETIME_SECONDS = 600
ERROR_TEXT_LIMIT = 500
NOTES_LIMIT = 500
# The app has one Spanish translation, Play has one Spanish per region.
NOTES_LANGUAGES = {
    "NOTES_EN": ["en-US"],
    "NOTES_PT_BR": ["pt-BR"],
    "NOTES_RU": ["ru-RU"],
    "NOTES_ES": ["es-419", "es-ES"],
}


class Stop(Exception):
    pass


def release_notes(env):
    notes = []
    for variable, languages in NOTES_LANGUAGES.items():
        # GitHub's form has one-line fields, so a line break is typed as \n.
        text = env.get(variable, "").replace("\\n", "\n").strip()
        if not text:
            if variable == "NOTES_EN":
                raise Stop("the English notes are empty")
            continue
        if len(text) > NOTES_LIMIT:
            raise Stop(f"{variable} has {len(text)} characters, Google Play takes {NOTES_LIMIT}")
        notes += [{"language": language, "text": text} for language in languages]
    return notes


def rollout(value):
    value = value.strip()
    if not re.fullmatch(r"[0-9]{1,3}(\.[0-9]{1,2})?", value) or not 0 < float(value) <= 100:
        raise Stop(f"rollout must be a percentage above 0, up to 100, not {value!r}")
    if float(value) == 100:
        return {"status": "completed"}
    return {"status": "inProgress", "userFraction": round(float(value) / 100, 4)}


def tested_version_codes(internal, version):
    releases = internal.get("releases", [])
    for release in releases:
        if release.get("name") == version and release.get("status") == "completed":
            return release["versionCodes"]
    found = ", ".join(release.get("name", "?") for release in releases) or "nothing"
    raise Stop(f"{version} isn't on internal testing, which has {found}")


def check_production(production, version, version_codes):
    for release in production.get("releases", []):
        if set(release.get("versionCodes", [])) & set(version_codes):
            if release["status"] == "completed":
                raise Stop(f"{version} was already sent to production")
            if release["status"] == "halted":
                raise Stop(f"the rollout of {version} was halted: resume it in Play Console")


def request(method, url, token=None, body=None, form=None):
    headers = {"Authorization": f"Bearer {token}"} if token else {}
    data = None
    if form is not None:
        data = urllib.parse.urlencode(form).encode()
    elif body is not None:
        data = json.dumps(body).encode()
        headers["Content-Type"] = "application/json"
    elif method == "POST":
        data = b""
    try:
        with urllib.request.urlopen(
            urllib.request.Request(url, data=data, headers=headers, method=method),
            timeout=REQUEST_TIMEOUT_SECONDS,
        ) as response:
            return json.loads(response.read() or b"{}")
    except urllib.error.HTTPError as error:
        text = error.read().decode(errors="replace")
        try:
            message = json.loads(text)["error"]["message"]
        except (ValueError, KeyError, TypeError):
            message = text[:ERROR_TEXT_LIMIT]
        if error.code == 403:
            message += (
                " (in Play Console, the service account needs the permission to release to"
                " production for this app)"
            )
        raise Stop(f"Google Play answered {error.code}: {message}") from None


def access_token(account):
    def encode(data):
        return base64.urlsafe_b64encode(data).rstrip(b"=")

    now = int(time.time())
    claims = {
        "iss": account["client_email"],
        "scope": SCOPE,
        "aud": TOKEN_URL,
        "iat": now,
        "exp": now + TOKEN_LIFETIME_SECONDS,
    }
    unsigned = b".".join(
        encode(json.dumps(part).encode()) for part in ({"alg": "RS256", "typ": "JWT"}, claims)
    )
    with tempfile.TemporaryDirectory() as folder:
        key = os.path.join(folder, "key.pem")
        with open(key, "w", opener=lambda path, flags: os.open(path, flags, 0o600)) as file:
            file.write(account["private_key"])
        signature = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", key],
            input=unsigned,
            capture_output=True,
            check=True,
        ).stdout
    grant = {
        "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
        "assertion": b".".join((unsigned, encode(signature))).decode(),
    }
    return request("POST", TOKEN_URL, form=grant)["access_token"]


def run(env):
    version = env["RELEASE_VERSION"].strip()
    check_only = env["CHECK_ONLY"] == "true"
    release = {"name": version, **rollout(env["ROLLOUT"]), "releaseNotes": release_notes(env)}

    if not env.get("PLAY_SERVICE_ACCOUNT_JSON"):
        raise Stop("the GOOGLE_PLAY_SERVICE_ACCOUNT_JSON secret is missing")
    token = access_token(json.loads(env["PLAY_SERVICE_ACCOUNT_JSON"]))

    edit = f"{API}/{request('POST', API, token, body={})['id']}"
    sent = False
    try:
        codes = tested_version_codes(request("GET", f"{edit}/tracks/internal", token), version)
        check_production(request("GET", f"{edit}/tracks/production", token), version, codes)
        release["versionCodes"] = codes
        track = {"track": "production", "releases": [release]}
        request("PUT", f"{edit}/tracks/production", token, body=track)
        if check_only:
            request("POST", f"{edit}:validate", token)
        else:
            # Play's default cancels a review in progress and starts over.
            behavior = "changesInReviewBehavior=ERROR_IF_IN_REVIEW"
            request("POST", f"{edit}:commit?{behavior}", token)
            sent = True
    finally:
        if not sent:
            try:
                request("DELETE", edit, token)
            except (Stop, OSError):
                pass  # an abandoned edit expires by itself
    return release, sent


def summary(release, sent):
    share = release.get("userFraction", 1) * 100
    title = "Sent to Google's review" if sent else "Google Play accepts this release; nothing was sent"
    lines = [
        f"### {title}",
        "",
        f"`{release['name']}` (versionCode `{', '.join(release['versionCodes'])}`),"
        f" for {share:g}% of people on production.",
    ]
    for note in release["releaseNotes"]:
        quoted = "\n".join(f"> {line}" for line in note["text"].split("\n"))
        lines += ["", f"**{note['language']}**", "", quoted]
    return "\n".join(lines) + "\n"


def main():
    try:
        text = summary(*run(os.environ))
    except Stop as stop:
        print(f"::error::{stop}".replace("\n", " "))
        sys.exit(1)
    print(text)
    if path := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(path, "a", encoding="utf-8") as file:
            file.write(text)


if __name__ == "__main__":
    main()
