"""App Store Connect setup for CleanOrbit.
  status   list the app record, bundle IDs and their capabilities
  bundle   register com.neuralorbitx.cleanorbit (+ .widget) with App Groups
Usage: python3 tools/asc_setup.py status|bundle
"""
import sys, json
sys.path.insert(0, "tools")
from asc_api import call, get_all, BUNDLE

IDS = {BUNDLE: "CleanOrbit", BUNDLE + ".widget": "CleanOrbit Widget"}

def bundles():
    return {b["attributes"]["identifier"]: b for b in get_all("/v1/bundleIds", {"limit": 200})
            if b["attributes"]["identifier"].startswith(BUNDLE)}

def status():
    apps = get_all("/v1/apps", {"filter[bundleId]": BUNDLE})
    print("app record:", [(a["id"], a["attributes"]["name"]) for a in apps] or "NOT CREATED YET")
    for ident, b in bundles().items():
        caps = get_all(f"/v1/bundleIds/{b['id']}/bundleIdCapabilities")
        print(ident, b["id"], [c["attributes"].get("capabilityType") for c in caps])

def register():
    have = bundles()
    for ident, name in IDS.items():
        if ident not in have:
            r = call("POST", "/v1/bundleIds", data=json.dumps({"data": {"type": "bundleIds",
                     "attributes": {"identifier": ident, "name": name, "platform": "IOS"}}}))
            print("register", ident, r.status_code, r.text[:300] if r.status_code >= 300 else "")
    for ident, b in bundles().items():
        caps = [c["attributes"].get("capabilityType") for c in get_all(f"/v1/bundleIds/{b['id']}/bundleIdCapabilities")]
        if "APP_GROUPS" not in caps:
            r = call("POST", "/v1/bundleIdCapabilities", data=json.dumps({"data": {"type": "bundleIdCapabilities",
                     "attributes": {"capabilityType": "APP_GROUPS"},
                     "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": b["id"]}}}}}))
            print("app groups on", ident, r.status_code, r.text[:300] if r.status_code >= 300 else "")
    status()

{"status": status, "bundle": register}[sys.argv[1] if len(sys.argv) > 1 else "status"]()
