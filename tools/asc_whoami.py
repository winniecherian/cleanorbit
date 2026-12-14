"""Checks what the API key can do (signing needs certificates and profiles access)."""
import sys, os
sys.path.insert(0, "tools")
from asc_api import call
for path in ["/v1/apps?limit=1", "/v1/certificates?limit=5", "/v1/profiles?limit=5", "/v1/bundleIds?limit=1", "/v1/users?limit=1"]:
    r = call("GET", path)
    print(path, r.status_code, "" if r.status_code < 300 else r.text[:200])
p8 = os.environ["ASC_KEY_P8"]
print("p8 lines:", p8.count("\n") + 1, "starts ok:", p8.strip().startswith("-----BEGIN PRIVATE KEY-----"),
      "ends ok:", p8.strip().endswith("-----END PRIVATE KEY-----"), "has CR:", "\r" in p8,
      "key id len:", len(os.environ["ASC_KEY_ID"]), "issuer len:", len(os.environ["ASC_ISSUER_ID"]),
      "key id spaces:", os.environ["ASC_KEY_ID"] != os.environ["ASC_KEY_ID"].strip(),
      "issuer spaces:", os.environ["ASC_ISSUER_ID"] != os.environ["ASC_ISSUER_ID"].strip())
print("issuer matches ASC page:", os.environ["ASC_ISSUER_ID"] == "af516240-d59c-4477-a41f-af2bc86f893c")
print("key id matches ASC page:", os.environ["ASC_KEY_ID"] == "89T7S275N4")
print("p8 line lengths:", [len(l) for l in p8.split("\n")], "trailing spaces:", any(l != l.rstrip() for l in p8.split("\n")),
      "non-ascii:", any(ord(c) > 127 for c in p8))
