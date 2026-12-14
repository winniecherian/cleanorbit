"""Shows uploaded builds and their TestFlight state."""
import sys
sys.path.insert(0, "tools")
from asc_api import call, get_all, BUNDLE
aid = get_all("/v1/apps", {"filter[bundleId]": BUNDLE})[0]["id"]
r = call("GET", "/v1/builds", params={"filter[app]": aid, "limit": 20, "include": "buildBetaDetail,preReleaseVersion", "sort": "-uploadedDate"})
j = r.json(); print("HTTP", r.status_code, len(j.get("data", [])), "builds")
inc = {(i["type"], i["id"]): i for i in j.get("included", [])}
for b in j.get("data", []):
    a = b["attributes"]
    d = b["relationships"].get("buildBetaDetail", {}).get("data")
    bd = inc.get(("buildBetaDetails", d["id"]), {}).get("attributes", {}) if d else {}
    print(a.get("version"), a.get("uploadedDate"), a.get("processingState"), "expired" if a.get("expired") else "",
          "usesEncryption" , a.get("usesNonExemptEncryption"), "internal:", bd.get("internalBuildState"), "external:", bd.get("externalBuildState"))
r = call("GET", f"/v1/apps/{aid}/preReleaseVersions"); print("prerelease versions:", [v["attributes"].get("version") for v in r.json().get("data", [])])
for g in get_all(f"/v1/apps/{aid}/betaGroups"):
    print("group", g["attributes"]["name"], "internal", g["attributes"].get("isInternalGroup"), "allBuilds", g["attributes"].get("hasAccessToAllBuilds"))
