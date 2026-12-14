"""Internal TestFlight group with the account owner, so every uploaded build can be installed."""
import sys, json
sys.path.insert(0, "tools")
from asc_api import call, get_all, BUNDLE
EMAIL = "winniecherian@gmail.com"
aid = get_all("/v1/apps", {"filter[bundleId]": BUNDLE})[0]["id"]
groups = get_all(f"/v1/apps/{aid}/betaGroups")
g = next((g for g in groups if g["attributes"].get("isInternalGroup")), None)
if not g:
    r = call("POST", "/v1/betaGroups", data=json.dumps({"data": {"type": "betaGroups",
             "attributes": {"name": "Owner", "isInternalGroup": True, "hasAccessToAllBuilds": True},
             "relationships": {"app": {"data": {"type": "apps", "id": aid}}}}}))
    print("create internal group:", r.status_code, r.text[:300] if r.status_code >= 300 else "")
    g = r.json().get("data")
testers = get_all(f"/v1/betaGroups/{g['id']}/betaTesters")
if not any(t["attributes"].get("email") == EMAIL for t in testers):
    r = call("POST", "/v1/betaTesters", data=json.dumps({"data": {"type": "betaTesters",
             "attributes": {"email": EMAIL, "firstName": "Owner", "lastName": "CleanOrbit"},
             "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": g["id"]}]}}}}))
    print("add tester:", r.status_code, r.text[:300] if r.status_code >= 300 else "")
for b in get_all("/v1/builds", {"filter[app]": aid, "limit": 10}):
    a = b["attributes"]
    print("build", a.get("version"), a.get("processingState"), "expired" if a.get("expired") else "")
print("group", g["attributes"]["name"], "testers:", [t["attributes"].get("email") for t in get_all(f"/v1/betaGroups/{g['id']}/betaTesters")])
