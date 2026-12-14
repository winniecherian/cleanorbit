"""Shared App Store Connect API helpers (JWT auth, call, get_all).
Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID
"""
import os, sys, time, json, jwt, requests

BASE = "https://api.appstoreconnect.apple.com"
KEY_ID, ISSUER, P8 = os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"], os.environ["ASC_KEY_P8"]
BUNDLE = os.environ.get("BUNDLE_ID", "com.neuralorbitx.cleanorbit")

def token():
    now = int(time.time())
    return jwt.encode({"iss": ISSUER, "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
                      P8, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"})

S = requests.Session()
def call(method, path, **kw):
    for attempt in range(5):
        r = S.request(method, path if path.startswith("http") else BASE + path,
                      headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"}, timeout=60, **kw)
        if r.status_code == 429 or r.status_code >= 500:
            time.sleep(5 * (attempt + 1)); continue
        return r
    return r

def get_all(path, params=None):
    out, url = [], path
    while url:
        r = call("GET", url, params=params if url == path else None)
        r.raise_for_status()
        j = r.json(); out += j["data"]; url = j.get("links", {}).get("next")
    return out

