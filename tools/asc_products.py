"""Creates CleanOrbit Pro products and sets the cheap worldwide price bands.
  inspect   show what exists
  apply     create anything missing (group, monthly, yearly + 7-day trial, lifetime) and set prices
Bands (US-dollar equivalents): A $1.99 / $9.99 / $14.99, B $0.99 / $4.99 / $7.99, C $0.49 / $2.99 / $4.99,
India set directly: Rs 49 / Rs 249 / Rs 399. Not offered in the EU (same as RainPulse).
"""
import sys, json
sys.path.insert(0, "tools")
from asc_api import call, get_all, BUNDLE

PRODUCTS = {
    "cleanorbit.pro.monthly": {"kind": "sub", "name": "Pro Monthly", "period": "ONE_MONTH",
                               "usd": {"A": 1.99, "B": 0.99, "C": 0.49}, "inr": 49},
    "cleanorbit.pro.yearly": {"kind": "sub", "name": "Pro Yearly", "period": "ONE_YEAR", "trial": "ONE_WEEK",
                              "usd": {"A": 9.99, "B": 4.99, "C": 2.99}, "inr": 249},
    "cleanorbit.pro.lifetime": {"kind": "iap", "name": "Pro Lifetime",
                                "usd": {"A": 14.99, "B": 7.99, "C": 4.99}, "inr": 399},
}
DESC = "Unlimited cleaning, compression and Protect People"  # max 55 chars
EU = {"AUT", "BEL", "BGR", "HRV", "CYP", "CZE", "DNK", "EST", "FIN", "FRA", "DEU", "GRC", "HUN", "IRL",
      "ITA", "LVA", "LTU", "LUX", "MLT", "NLD", "POL", "PRT", "ROU", "SVK", "SVN", "ESP", "SWE"}
BAND_A = {"USA", "CAN", "GBR", "CHE", "LIE", "NOR", "ISL", "AUS", "NZL", "JPN", "SGP", "HKG", "ARE", "SAU",
          "QAT", "KWT", "BHR", "OMN", "ISR", "MCO", "MAC"}
BAND_C = {"IND", "IDN", "PHL", "VNM", "PAK", "BGD", "EGY", "NGA", "KEN", "BRA", "COL", "ARG", "PER", "LKA", "NPL",
          "GHA", "TZA", "UGA", "MAR", "DZA", "TUN", "BOL", "PRY", "ECU", "GTM", "HND", "NIC", "SLV", "KHM", "LAO",
          "MMR", "MNG", "UZB", "KAZ", "KGZ", "TJK", "ETH", "ZWE", "ZMB", "MOZ", "CMR", "SEN", "CIV", "MDG", "MWI",
          "RWA", "AGO", "NAM", "BWA", "JAM", "DOM", "UKR", "AZE", "ARM", "GEO", "MDA", "BLR", "IRQ", "JOR", "LBN",
          "LBY", "YEM", "VEN", "SRB", "MKD", "ALB", "BIH", "MNE"}

def band(t):
    return "A" if t in BAND_A else "C" if t in BAND_C else "B"

def post(path, body, what):
    r = call("POST", path, data=json.dumps(body))
    if r.status_code >= 300:
        print("  !", what, r.status_code, r.text[:400])
        return None
    return r.json()["data"]

def rel(type_, id_):
    return {"data": {"type": type_, "id": id_}}

def app_id():
    apps = get_all("/v1/apps", {"filter[bundleId]": BUNDLE})
    if not apps:
        sys.exit("No App Store Connect app record for " + BUNDLE)
    return apps[0]["id"]

def territories():
    return [t["id"] for t in get_all("/v1/territories", {"limit": 200}) if t["id"] not in EU]

def nearest(points, target):
    return min(points, key=lambda p: abs(float(p["attributes"]["customerPrice"]) - target))

# ---------- subscriptions ----------
def ensure_group(aid):
    groups = get_all(f"/v1/apps/{aid}/subscriptionGroups")
    g = next((g for g in groups if g["attributes"]["referenceName"] == "CleanOrbit Pro"), None)
    if not g:
        g = post("/v1/subscriptionGroups", {"data": {"type": "subscriptionGroups", "attributes": {"referenceName": "CleanOrbit Pro"},
                                                     "relationships": {"app": rel("apps", aid)}}}, "group")
        post("/v1/subscriptionGroupLocalizations", {"data": {"type": "subscriptionGroupLocalizations",
             "attributes": {"name": "CleanOrbit Pro", "locale": "en-US"},
             "relationships": {"subscriptionGroup": rel("subscriptionGroups", g["id"])}}}, "group localization")
        print("created group", g["id"])
    return g

def ensure_sub(gid, pid, spec):
    subs = get_all(f"/v1/subscriptionGroups/{gid}/subscriptions")
    s = next((s for s in subs if s["attributes"]["productId"] == pid), None)
    if s:
        locs = get_all(f"/v1/subscriptions/{s['id']}/subscriptionLocalizations")
        if not locs:
            post("/v1/subscriptionLocalizations", {"data": {"type": "subscriptionLocalizations",
                 "attributes": {"name": spec["name"], "locale": "en-US", "description": DESC},
                 "relationships": {"subscription": rel("subscriptions", s["id"])}}}, pid + " localization")
            print("added localization", pid)
        return s, False
    s = post("/v1/subscriptions", {"data": {"type": "subscriptions", "attributes": {
        "name": spec["name"], "productId": pid, "subscriptionPeriod": spec["period"], "familySharable": True, "groupLevel": 1,
        "reviewNote": "Unlocks unlimited deletions, compression and Protect People. Free plan allows 50 deletions a day."},
        "relationships": {"group": rel("subscriptionGroups", gid)}}}, pid)
    post("/v1/subscriptionLocalizations", {"data": {"type": "subscriptionLocalizations",
         "attributes": {"name": spec["name"], "locale": "en-US", "description": DESC},
         "relationships": {"subscription": rel("subscriptions", s["id"])}}}, pid + " localization")
    print("created", pid, s["id"])
    return s, True

def sub_prices(s, spec, terrs):
    sid = s["id"]
    us = get_all(f"/v1/subscriptions/{sid}/pricePoints", {"filter[territory]": "USA", "limit": 200})
    by_band = {}
    for b, usd in spec["usd"].items():
        base = nearest(us, usd)
        eq = get_all(f"/v1/subscriptionPricePoints/{base['id']}/equalizations", {"include": "territory", "limit": 200})
        pts = {e["relationships"]["territory"]["data"]["id"]: e for e in eq}
        pts["USA"] = base
        by_band[b] = pts
    india = nearest(get_all(f"/v1/subscriptions/{sid}/pricePoints", {"filter[territory]": "IND", "limit": 200}), spec["inr"])
    ok = fail = 0
    for t in terrs:
        pt = india if t == "IND" else by_band[band(t)].get(t)
        if not pt:
            continue
        r = call("POST", "/v1/subscriptionPrices", data=json.dumps({"data": {"type": "subscriptionPrices",
                 "attributes": {"preserveCurrentPrice": False},
                 "relationships": {"subscription": rel("subscriptions", sid),
                                   "subscriptionPricePoint": rel("subscriptionPricePoints", pt["id"]),
                                   "territory": rel("territories", t)}}}))
        if r.status_code < 300: ok += 1
        else:
            fail += 1
            if fail <= 3: print("  ! price", t, r.status_code, r.text[:300])
    print(f"  {s['attributes']['productId']}: prices set {ok}, failed {fail}")

def sub_availability(s, terrs):
    r = call("POST", "/v1/subscriptionAvailabilities", data=json.dumps({"data": {"type": "subscriptionAvailabilities",
             "attributes": {"availableInNewTerritories": False},
             "relationships": {"subscription": rel("subscriptions", s["id"]),
                               "availableTerritories": {"data": [{"type": "territories", "id": t} for t in terrs]}}}}))
    print("  availability:", r.status_code, "" if r.status_code < 300 else r.text[:300])

def sub_trial(s, duration, terrs):
    have = get_all(f"/v1/subscriptions/{s['id']}/introductoryOffers", {"limit": 200})
    if have:
        print(f"  trial offers already set ({len(have)})"); return
    ok = 0
    for t in terrs:
        r = call("POST", "/v1/subscriptionIntroductoryOffers", data=json.dumps({"data": {"type": "subscriptionIntroductoryOffers",
                 "attributes": {"duration": duration, "offerMode": "FREE_TRIAL", "numberOfPeriods": 1},
                 "relationships": {"subscription": rel("subscriptions", s["id"]), "territory": rel("territories", t)}}}))
        ok += r.status_code < 300
        if r.status_code >= 300 and ok == 0: print("  ! trial", t, r.status_code, r.text[:300])
    print(f"  7-day free trial in {ok} territories")

# ---------- lifetime (non-consumable) ----------
def ensure_iap(aid, pid, spec, terrs):
    iaps = get_all(f"/v1/apps/{aid}/inAppPurchasesV2", {"limit": 200})
    i = next((i for i in iaps if i["attributes"]["productId"] == pid), None)
    if not i:
        i = post("/v2/inAppPurchases", {"data": {"type": "inAppPurchases", "attributes": {
            "name": spec["name"], "productId": pid, "inAppPurchaseType": "NON_CONSUMABLE", "familySharable": True,
            "reviewNote": "One-time purchase that unlocks Pro forever."},
            "relationships": {"app": rel("apps", aid)}}}, pid)
        post("/v1/inAppPurchaseLocalizations", {"data": {"type": "inAppPurchaseLocalizations",
             "attributes": {"name": spec["name"], "locale": "en-US", "description": "Pay once, keep Pro forever."},
             "relationships": {"inAppPurchaseV2": rel("inAppPurchases", i["id"])}}}, pid + " localization")
        print("created", pid, i["id"])
    else:
        return
    iid = i["id"]
    us = get_all(f"/v2/inAppPurchases/{iid}/pricePoints", {"filter[territory]": "USA", "limit": 200})
    base = nearest(us, spec["usd"]["A"])
    manual = [base]
    for b in ("B", "C"):
        pt = nearest(us, spec["usd"][b])
        eq = get_all(f"/v1/inAppPurchasePricePoints/{pt['id']}/equalizations", {"include": "territory", "limit": 200})
        manual += [e for e in eq if band(e["relationships"]["territory"]["data"]["id"]) == b
                   and e["relationships"]["territory"]["data"]["id"] in terrs
                   and e["relationships"]["territory"]["data"]["id"] != "IND"]
    manual.append(nearest(get_all(f"/v2/inAppPurchases/{iid}/pricePoints", {"filter[territory]": "IND", "limit": 200}), spec["inr"]))
    included = [{"type": "inAppPurchasePrices", "id": f"${{p{n}}}", "attributes": {"startDate": None},
                 "relationships": {"inAppPurchasePricePoint": rel("inAppPurchasePricePoints", p["id"])}}
                for n, p in enumerate(manual)]
    r = call("POST", "/v1/inAppPurchasePriceSchedules", data=json.dumps({"data": {"type": "inAppPurchasePriceSchedules",
             "relationships": {"inAppPurchase": rel("inAppPurchases", iid), "baseTerritory": rel("territories", "USA"),
                               "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": x["id"]} for x in included]}}},
             "included": included}))
    print(f"  {pid}: price schedule ({len(manual)} manual prices):", r.status_code, "" if r.status_code < 300 else r.text[:400])
    r = call("POST", "/v1/inAppPurchaseAvailabilities", data=json.dumps({"data": {"type": "inAppPurchaseAvailabilities",
             "attributes": {"availableInNewTerritories": False},
             "relationships": {"inAppPurchase": rel("inAppPurchases", iid),
                               "availableTerritories": {"data": [{"type": "territories", "id": t} for t in terrs]}}}}))
    print("  availability:", r.status_code, "" if r.status_code < 300 else r.text[:300])

def inspect(aid):
    for g in get_all(f"/v1/apps/{aid}/subscriptionGroups"):
        print("group", g["attributes"]["referenceName"])
        for s in get_all(f"/v1/subscriptionGroups/{g['id']}/subscriptions"):
            a = s["attributes"]
            n = len(get_all(f"/v1/subscriptions/{s['id']}/prices", {"limit": 200}))
            print(f"  {a['productId']} state={a.get('state')} family={a.get('familySharable')} prices={n}")
    for i in get_all(f"/v1/apps/{aid}/inAppPurchasesV2", {"limit": 200}):
        print("  iap", i["attributes"]["productId"], i["attributes"].get("state"))

def main(mode):
    aid = app_id()
    print("app", aid)
    if mode == "apply":
        terrs = territories()
        print(len(terrs), "territories (EU excluded)")
        g = ensure_group(aid)
        for pid, spec in PRODUCTS.items():
            if spec["kind"] == "sub":
                s, new = ensure_sub(g["id"], pid, spec)
                if not new:
                    continue
                sub_availability(s, terrs)
                sub_prices(s, spec, terrs)
                if spec.get("trial"):
                    sub_trial(s, spec["trial"], terrs)
            else:
                ensure_iap(aid, pid, spec, terrs)
    inspect(aid)

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "inspect")
