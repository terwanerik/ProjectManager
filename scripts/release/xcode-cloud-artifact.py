#!/usr/bin/env python3
"""Wait for the Xcode Cloud build of a commit and download its notarized app.

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY, XCODE_CLOUD_PRODUCT_ID,
RELEASE_SHA, RELEASE_TAG. Usage: xcode-cloud-artifact.py <out.zip>
"""
import base64
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import xcode_cloud  # noqa: E402

API = "https://api.appstoreconnect.apple.com"
POLL_SECONDS = 60
TIMEOUT_SECONDS = 75 * 60


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(der):
    """Convert a DER ECDSA signature to 64 bytes r||s."""
    assert der[0] == 0x30, "not a DER sequence"
    i = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    parts = []
    for _ in range(2):
        assert der[i] == 0x02, "not a DER integer"
        n = der[i + 1]
        parts.append(der[i + 2 : i + 2 + n].lstrip(b"\x00").rjust(32, b"\x00"))
        i += 2 + n
    return b"".join(parts)


def make_jwt(key_id, issuer_id, private_key):
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    now = int(time.time())
    claims = {"iss": issuer_id, "iat": now, "exp": now + 15 * 60, "aud": "appstoreconnect-v1"}
    signing_input = (
        b64url(json.dumps(header, separators=(",", ":")).encode())
        + "."
        + b64url(json.dumps(claims, separators=(",", ":")).encode())
    )
    fd, path = tempfile.mkstemp(suffix=".p8")  # mkstemp creates the file 0600
    try:
        with os.fdopen(fd, "w") as f:
            f.write(private_key)
        der = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", path],
            input=signing_input.encode(),
            capture_output=True,
            check=True,
        ).stdout
    finally:
        os.remove(path)
    return signing_input + "." + b64url(der_to_raw(der))


def request(url):
    token = make_jwt(
        os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"], os.environ["ASC_PRIVATE_KEY"]
    )
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    return urllib.request.urlopen(req, timeout=60)


def get_json(path):
    with request(API + path) as resp:
        return json.load(resp)


def main():
    out = sys.argv[1]
    product = os.environ["XCODE_CLOUD_PRODUCT_ID"]
    # GitHub does not let a workflow override GITHUB_SHA (the commit the workflow ran from, not the tag's).
    sha = os.environ["RELEASE_SHA"]
    tag = os.environ["RELEASE_TAG"]

    deadline = time.time() + TIMEOUT_SECONDS
    while True:
        runs = get_json(f"/v1/ciProducts/{product}/buildRuns?sort=-number&limit=20&include=sourceBranchOrTag")
        run = xcode_cloud.pick_build_run(runs, sha, tag)
        if run is None:
            print(f"No Xcode Cloud run for tag {tag} at {sha[:8]} yet.", flush=True)
        else:
            attrs = run["attributes"]
            progress = attrs.get("executionProgress")
            print(f"Run {run['id']}: {progress} {attrs.get('completionStatus')}", flush=True)
            if progress == "COMPLETE":
                break
        if time.time() > deadline:
            sys.exit("error: timed out waiting for the Xcode Cloud build")
        time.sleep(POLL_SECONDS)

    if run["attributes"].get("completionStatus") != "SUCCEEDED":
        sys.exit(f"error: Xcode Cloud run ended {run['attributes'].get('completionStatus')}")

    archives = xcode_cloud.pick_archive_actions(
        get_json(f"/v1/ciBuildRuns/{run['id']}/actions")
    )
    if not archives:
        sys.exit("error: no ARCHIVE action in the run")
    artifacts = []
    for action in archives:
        artifacts.extend(get_json(f"/v1/ciBuildActions/{action['id']}/artifacts")["data"])
    for a in artifacts:
        print(f"Artifact: {a['attributes'].get('fileType')} {a['attributes'].get('fileName')}")
    artifact = xcode_cloud.pick_notarized_artifact(artifacts)
    if artifact is None:
        sys.exit("error: no notarized app among the artifacts above")

    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    # The download URL is pre-signed, so no Authorization header.
    with urllib.request.urlopen(artifact["attributes"]["downloadUrl"], timeout=600) as resp, open(
        out, "wb"
    ) as f:
        while chunk := resp.read(1 << 20):
            f.write(chunk)
    print(f"Downloaded {out}")


if __name__ == "__main__":
    main()
