"""Preflight checks before a TestFlight upload.

Reads ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8_BASE64 and APPLE_TEAM_ID from
the environment. ASC_PRIVATE_KEY_PATH may point at a decoded .p8 file
instead of the base64 value. Checks that bundle IDs and the App Group are
visible through the App Store Connect API, and that an app record exists
for the app bundle ID. A missing app record fails the run, because the
API cannot create one.

Uses only the Python standard library. Signing tries the helpers in
tools/asc.py when the cryptography package is present, and falls back to
the openssl command on macOS and Linux runners.

Run the offline checks with:

    py tools/testflight_preflight.py --self-test
"""

import base64
import json
import os
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

BUNDLE_ID = "com.zeydev.sill"
WIDGET_BUNDLE_ID = "com.zeydev.sill.widget"
APP_GROUP_ID = "group.com.zeydev.sill"
API_BASE = "https://api.appstoreconnect.apple.com"
REQUIRED_SECRETS = ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_P8_BASE64", "APPLE_TEAM_ID")


def b64url(value):
    return base64.urlsafe_b64encode(value).rstrip(b"=").decode("ascii")


def signing_input(key_id, issuer, now=None):
    if now is None:
        now = int(time.time())
    header = b64url(json.dumps(
        {"alg": "ES256", "kid": key_id, "typ": "JWT"}, separators=(",", ":")
    ).encode("utf-8"))
    payload = b64url(json.dumps(
        {"iss": issuer, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
        separators=(",", ":"),
    ).encode("utf-8"))
    return f"{header}.{payload}"


def der_to_raw(der):
    """Convert a DER ECDSA signature (two integers) to raw r||s form."""
    values = []
    pos = 0

    def read_length(data, index):
        first = data[index]
        index += 1
        if first < 0x80:
            return first, index
        count = first & 0x7F
        return int.from_bytes(data[index:index + count], "big"), index + count

    if not der or der[0] != 0x30:
        raise ValueError("signature is not a DER sequence")
    total, pos = read_length(der, 1)
    end = pos + total
    while pos < end:
        if der[pos] != 0x02:
            raise ValueError("signature integer expected")
        length, pos = read_length(der, pos + 1)
        raw = der[pos:pos + length]
        pos += length
        values.append(int.from_bytes(raw, "big").to_bytes(32, "big"))
    if len(values) != 2:
        raise ValueError("signature must hold two integers")
    return values[0] + values[1]


def load_key_bytes(env):
    """Return .p8 bytes from ASC_PRIVATE_KEY_PATH or ASC_KEY_P8_BASE64."""
    key_path = env.get("ASC_PRIVATE_KEY_PATH")
    if key_path:
        return Path(key_path).expanduser().read_bytes()
    encoded = "".join(env.get("ASC_KEY_P8_BASE64", "").split())
    if not encoded:
        raise ValueError("ASC_KEY_P8_BASE64 is empty and ASC_PRIVATE_KEY_PATH is not set")
    return base64.b64decode(encoded, validate=True)


def make_token(key_id, issuer, key_bytes):
    message = signing_input(key_id, issuer).encode("ascii")
    # Reuse tools/asc.py when cryptography is installed. It does the same
    # ES256 signing as this script, so either path yields a valid token.
    try:
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        import asc
        from cryptography.hazmat.primitives import serialization

        key = serialization.load_pem_private_key(key_bytes, password=None)
        return asc.make_token(key_id, issuer, key)
    except Exception:
        pass
    # Fall back to openssl, which ships on GitHub macOS runners.
    tmp = None
    try:
        with tempfile.NamedTemporaryFile("wb", suffix=".p8", delete=False) as handle:
            handle.write(key_bytes)
            tmp = handle.name
        import subprocess

        result = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", tmp],
            input=message, capture_output=True, timeout=30, check=False,
        )
        if result.returncode != 0 or not result.stdout:
            detail = result.stderr.decode("utf-8", errors="replace").strip()
            raise ValueError(f"openssl signing failed: {detail or 'no signature returned'}")
        return message.decode("ascii") + "." + b64url(der_to_raw(result.stdout))
    finally:
        if tmp:
            Path(tmp).unlink(missing_ok=True)


def missing_secrets(env):
    missing = []
    for name in REQUIRED_SECRETS:
        if name == "ASC_KEY_P8_BASE64" and env.get("ASC_PRIVATE_KEY_PATH"):
            continue
        if not (env.get(name) or "").strip():
            missing.append(name)
    return missing


def manual_app_record_step():
    return (
        "No App Store Connect app record exists for "
        f"{BUNDLE_ID}. The API cannot create an app record, so create it once by hand:\n"
        "1. Open https://appstoreconnect.apple.com/apps and choose + then New App.\n"
        "2. Platform: iOS. Name: Sill - AI Widget Studio (plain Sill is taken). Primary language: English (U.S.).\n"
        f"3. Bundle ID: {BUNDLE_ID}. SKU: {BUNDLE_ID}.\n"
        "4. Save, then run the TestFlight workflow again."
    )


def manual_app_group_step(bundle_id):
    return (
        f"The App Group {APP_GROUP_ID} is not enabled on {bundle_id}. Fix it once by hand:\n"
        "1. Open https://developer.apple.com/account/resources/identifiers/list/bundleId\n"
        f"2. Open {bundle_id}, tick App Groups, and select {APP_GROUP_ID} (create the group there if it is absent).\n"
        "3. Save, then run the workflow again."
    )


def bundle_ids_from_response(payload):
    """Map bundle identifier to API id from a bundleIds list response."""
    found = {}
    for item in (payload or {}).get("data", []) or []:
        attrs = item.get("attributes", {}) or {}
        identifier = attrs.get("identifier") or attrs.get("bundleId")
        if identifier and item.get("id"):
            found[identifier] = item["id"]
    return found


def app_record_from_response(payload):
    """Return the first app record dict, or None when the list is empty."""
    data = (payload or {}).get("data") or []
    if not data:
        return None
    first = data[0]
    attrs = first.get("attributes", {}) or {}
    return {"id": first.get("id"), "bundleId": attrs.get("bundleId")}


def app_group_status_from_capabilities(payload):
    """True if APP_GROUPS is listed as enabled, False if listed disabled, else None."""
    seen = False
    for item in (payload or {}).get("data", []) or []:
        attrs = item.get("attributes", {}) or {}
        if attrs.get("capabilityType") != "APP_GROUPS":
            continue
        seen = True
        for flag in ("enabled", "isEnabled"):
            value = attrs.get(flag)
            if isinstance(value, bool):
                return value
        # The capabilities endpoint lists the capability only when it is
        # attached to the identifier, with no plain enabled flag.
        return True
    return False if seen else None


def app_group_status_from_list(payload):
    """True if group.com.zeydev.sill is in an appGroups list, False if checked and absent."""
    data = (payload or {}).get("data")
    if data is None:
        return None
    for item in data:
        attrs = item.get("attributes", {}) or {}
        identifier = attrs.get("identifier") or attrs.get("groupIdentifier")
        if identifier == APP_GROUP_ID:
            return True
    return False


def assess(bundle_map, app_record, app_group_status):
    """Build report lines and an ok flag from parsed API results. Pure."""
    lines = []
    ok = True
    for bundle_id in (BUNDLE_ID, WIDGET_BUNDLE_ID):
        if bundle_id in bundle_map:
            lines.append(f"Bundle ID {bundle_id} exists.")
        else:
            lines.append(
                f"Bundle ID {bundle_id} not found yet. "
                "Automatic signing will create it during archive."
            )
        status = app_group_status.get(bundle_id)
        if status is True:
            lines.append(f"App Group {APP_GROUP_ID} is enabled on {bundle_id}.")
        elif status is False:
            ok = False
            lines.append(manual_app_group_step(bundle_id))
        else:
            lines.append(
                f"App Group {APP_GROUP_ID} on {bundle_id} could not be verified "
                "through the API. Archive may still fail if it is not enabled."
            )
    if app_record:
        lines.append(
            f"App Store Connect app record exists for {BUNDLE_ID} "
            f"(id {app_record.get('id') or 'unknown'})."
        )
    else:
        ok = False
        lines.append(manual_app_record_step())
    return lines, ok


def api_get(token, path, params=None):
    if params:
        path = path + "?" + urllib.parse.urlencode(params)
    request = urllib.request.Request(
        API_BASE + path,
        headers={"Authorization": "Bearer " + token, "Accept": "application/json"},
        method="GET",
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            body = response.read().decode("utf-8", errors="replace")
            return response.status, json.loads(body) if body else {}
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", errors="replace")
        try:
            return exc.code, json.loads(body) if body else {}
        except ValueError:
            return exc.code, {}
    except urllib.error.URLError as exc:
        raise RuntimeError(f"connection error talking to App Store Connect: {exc.reason}") from exc


def check_app_group(token, bundle_api_id):
    status, payload = api_get(token, f"/v1/bundleIds/{bundle_api_id}/capabilities")
    print(f"[DEBUG-ent] capabilities HTTP {status} for bundleId {bundle_api_id}")
    if status == 200:
        result = app_group_status_from_capabilities(payload)
        if result is not None:
            return result
    # Fall back to the appGroups relationship when capabilities expose nothing.
    status, payload = api_get(token, f"/v1/bundleIds/{bundle_api_id}/appGroups")
    print(f"[DEBUG-ent] appGroups HTTP {status} for bundleId {bundle_api_id}: "
          f"{json.dumps(payload)[:400]}")
    if status == 200:
        return app_group_status_from_list(payload)
    return None


def run_preflight(env):
    missing = missing_secrets(env)
    if missing:
        for name in missing:
            print(f"Missing required secret: {name}", file=sys.stderr)
        print("See docs/setup/testflight.md for how to set each secret.", file=sys.stderr)
        return 2
    try:
        key_bytes = load_key_bytes(env)
        token = make_token(env["ASC_KEY_ID"], env["ASC_ISSUER_ID"], key_bytes)
    except Exception as exc:
        print(f"Configuration error: {exc}", file=sys.stderr)
        return 2
    try:
        bundle_map = {}
        app_group_status = {}
        for bundle_id in (BUNDLE_ID, WIDGET_BUNDLE_ID):
            status, payload = api_get(
                token, "/v1/bundleIds", {"filter[identifier]": bundle_id}
            )
            if status in (401, 403):
                print(
                    f"App Store Connect rejected the API key (HTTP {status}). Check ASC_KEY_ID, "
                    "ASC_ISSUER_ID, and ASC_KEY_P8_BASE64, and that the key is not revoked.",
                    file=sys.stderr,
                )
                return 2
            if status != 200:
                print(f"Bundle ID lookup for {bundle_id} returned HTTP {status}.", file=sys.stderr)
                continue
            bundle_map.update(bundle_ids_from_response(payload))
        for bundle_id in (BUNDLE_ID, WIDGET_BUNDLE_ID):
            if bundle_id in bundle_map:
                app_group_status[bundle_id] = check_app_group(token, bundle_map[bundle_id])
            else:
                app_group_status[bundle_id] = None
        status, payload = api_get(token, "/v1/apps", {"filter[bundleId]": BUNDLE_ID})
        app_record = app_record_from_response(payload) if status == 200 else None
        if status != 200:
            print(f"App record lookup returned HTTP {status}.", file=sys.stderr)
    except RuntimeError as exc:
        print(str(exc), file=sys.stderr)
        return 2
    lines, ok = assess(bundle_map, app_record, app_group_status)
    for line in lines:
        print(line)
    return 0 if ok else 1


def self_test():
    # b64url and signing input shape
    assert b64url(b"\xfb\xff") == "-_8"
    head = signing_input("KEYID12345", "ISSUER", now=1000)
    header_b64, payload_b64 = head.split(".")
    pad = lambda value: value + "=" * (-len(value) % 4)
    header = json.loads(base64.urlsafe_b64decode(pad(header_b64)))
    payload = json.loads(base64.urlsafe_b64decode(pad(payload_b64)))
    assert header == {"alg": "ES256", "kid": "KEYID12345", "typ": "JWT"}
    assert payload["iss"] == "ISSUER" and payload["iat"] == 1000 and payload["exp"] == 1600
    assert payload["aud"] == "appstoreconnect-v1"

    # DER to raw conversion, r=1 and s=2
    raw = der_to_raw(bytes.fromhex("3006020101020102"))
    assert raw == (1).to_bytes(32, "big") + (2).to_bytes(32, "big")
    # Leading zero byte on a high-bit integer is stripped to 32 bytes.
    raw = der_to_raw(bytes([0x30, 0x07, 0x02, 0x02, 0x00, 0x80, 0x02, 0x01, 0x01]))
    assert raw[:32] == (128).to_bytes(32, "big")

    # Secret checks
    assert missing_secrets({}) == list(REQUIRED_SECRETS)
    full = {name: "x" for name in REQUIRED_SECRETS}
    assert missing_secrets(full) == []
    via_path = dict(full)
    del via_path["ASC_KEY_P8_BASE64"]
    via_path["ASC_PRIVATE_KEY_PATH"] = "/tmp/key.p8"
    assert missing_secrets(via_path) == []

    # Key decoding from base64
    encoded = base64.b64encode(b"pem-bytes").decode("ascii")
    assert load_key_bytes({"ASC_KEY_P8_BASE64": encoded}) == b"pem-bytes"

    # Parsers
    bundles = bundle_ids_from_response({"data": [
        {"id": "B1", "attributes": {"identifier": BUNDLE_ID}},
        {"id": "B2", "attributes": {"identifier": WIDGET_BUNDLE_ID}},
    ]})
    assert bundles == {BUNDLE_ID: "B1", WIDGET_BUNDLE_ID: "B2"}
    assert bundle_ids_from_response({"data": []}) == {}
    assert bundle_ids_from_response(None) == {}

    caps_on = {"data": [{"attributes": {"capabilityType": "APP_GROUPS"}}]}
    caps_off = {"data": [{"attributes": {"capabilityType": "APP_GROUPS", "enabled": False}}]}
    caps_other = {"data": [{"attributes": {"capabilityType": "SIGN_IN_WITH_APPLE"}}]}
    assert app_group_status_from_capabilities(caps_on) is True
    assert app_group_status_from_capabilities(caps_off) is False
    assert app_group_status_from_capabilities(caps_other) is None

    groups = {"data": [{"attributes": {"identifier": APP_GROUP_ID}}]}
    assert app_group_status_from_list(groups) is True
    assert app_group_status_from_list({"data": []}) is False
    assert app_group_status_from_list({}) is None

    record = app_record_from_response(
        {"data": [{"id": "42", "attributes": {"bundleId": BUNDLE_ID}}]}
    )
    assert record == {"id": "42", "bundleId": BUNDLE_ID}
    assert app_record_from_response({"data": []}) is None

    # Assessment outcomes
    lines, ok = assess(bundles, record, {BUNDLE_ID: True, WIDGET_BUNDLE_ID: True})
    assert ok and any("app record exists" in line for line in lines)
    lines, ok = assess(bundles, None, {BUNDLE_ID: True, WIDGET_BUNDLE_ID: True})
    assert not ok
    text = "\n".join(lines)
    assert BUNDLE_ID in text and "New App" in text and "cannot create" in text
    lines, ok = assess({}, record, {BUNDLE_ID: None, WIDGET_BUNDLE_ID: None})
    assert ok and any("will create it" in line for line in lines)
    lines, ok = assess(bundles, record, {BUNDLE_ID: False, WIDGET_BUNDLE_ID: True})
    assert not ok and APP_GROUP_ID in "\n".join(lines)

    # Manual steps name the exact identifiers
    assert BUNDLE_ID in manual_app_record_step()
    assert APP_GROUP_ID in manual_app_group_step(WIDGET_BUNDLE_ID)
    assert WIDGET_BUNDLE_ID in manual_app_group_step(WIDGET_BUNDLE_ID)
    print("self-test passed")
    return 0


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    if argv == ["--self-test"]:
        return self_test()
    if argv:
        print("Usage: testflight_preflight.py [--self-test]", file=sys.stderr)
        return 2
    return run_preflight(os.environ)


if __name__ == "__main__":
    raise SystemExit(main())
