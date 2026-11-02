#!/usr/bin/env python3
"""End-to-end test of the RoadTripApp backend through Supabase's API, the same way the app talks to it.

Run from the repo root:
    python3 supabase/tests/api_test.py

Reads the project URL and publishable key from RoadTripApp/App/Secrets.swift
(or the SUPABASE_URL and SUPABASE_KEY environment variables). Needs only Python 3.

It signs in two anonymous test users, then checks that sign-up creates their rows,
that trips save and load correctly, that each user can only see and change their own
data, and that bad data is rejected. It deletes the trips it creates at the end.
Set KEEP_DATA=1 to leave one demo trip in the database so you can look at it.
"""

import json
import os
import re
import ssl
import sys
import urllib.error
import urllib.request
from pathlib import Path


def load_config():
    url, key = os.environ.get("SUPABASE_URL"), os.environ.get("SUPABASE_KEY")
    if url and key:
        return url.rstrip("/"), key
    secrets = Path(__file__).resolve().parents[2] / "RoadTripApp/App/Secrets.swift"
    text = secrets.read_text()
    url = re.search(r'supabaseURL = URL\(string: "([^"]+)"', text).group(1)
    key = re.search(r'supabaseKey = "([^"]+)"', text).group(1)
    return url.rstrip("/"), key


URL, KEY = load_config()
results = []

# python.org's macOS Python ships without trusted certificates; fall back to the system's.
SSL_CONTEXT = ssl.create_default_context()
if not SSL_CONTEXT.get_ca_certs() and os.path.exists("/etc/ssl/cert.pem"):
    SSL_CONTEXT.load_verify_locations("/etc/ssl/cert.pem")


def request(method, path, token=None, body=None, prefer=None):
    """Returns (status, parsed JSON or None)."""
    headers = {"apikey": KEY, "Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if prefer:
        headers["Prefer"] = prefer
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(URL + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=20, context=SSL_CONTEXT) as resp:
            raw = resp.read()
            return resp.status, json.loads(raw) if raw else None
    except urllib.error.HTTPError as err:
        raw = err.read()
        try:
            return err.code, json.loads(raw)
        except ValueError:
            return err.code, raw.decode(errors="replace")


def check(name, condition, detail=""):
    results.append(condition)
    print(f"{'PASS' if condition else 'FAIL'}  {name}" + ("" if condition or not detail else f"\n      {detail}"))


def sign_in_anonymously():
    status, body = request("POST", "/auth/v1/signup", body={})
    if status != 200 or "access_token" not in (body or {}):
        sys.exit(f"Anonymous sign-in failed ({status}): {body}\n"
                 "Turn on Authentication → Sign In / Providers → Allow anonymous sign-ins.")
    return body["access_token"], body["user"]["id"]


print(f"Testing {URL}\n")

# ── Sign-up ──
token_a, user_a = sign_in_anonymously()
token_b, user_b = sign_in_anonymously()
check("two anonymous users can sign in", bool(token_a and token_b and user_a != user_b))

status, rows = request("GET", "/rest/v1/user_settings?select=*", token_a)
check("sign-up creates default settings the user can read",
      status == 200 and len(rows) == 1 and rows[0]["user_id"] == user_a
      and rows[0]["default_max_detour_minutes"] == 10, f"{status} {rows}")

status, rows = request("GET", "/rest/v1/profiles?select=*", token_a)
check("sign-up creates a profile", status == 200 and len(rows) == 1 and rows[0]["id"] == user_a, f"{status} {rows}")

# ── User A saves a trip ──
places = [
    {"id": "api-test-sheetz", "name": "API Test Sheetz", "category": "gas",
     "latitude": 35.80, "longitude": -78.60, "address": "Raleigh, NC"},
    {"id": "seed-wilmington", "name": "Wilmington", "category": None,
     "latitude": 34.2257, "longitude": -77.9447, "address": "Wilmington, NC"},
]
status, trip_id = request("POST", "/rest/v1/rpc/save_trip", token_a,
                          {"trip_name": "API test: Beach weekend", "places": places})
check("user A can save a trip with save_trip", status == 200 and isinstance(trip_id, str), f"{status} {trip_id}")

select = "id,name,trip_waypoints(position,places(id,name,category))"
status, rows = request("GET", f"/rest/v1/trips?select={select}&id=eq.{trip_id}", token_a)
order = [w["places"]["id"] for w in sorted(rows[0]["trip_waypoints"], key=lambda w: w["position"])] if rows else []
check("user A can load the trip with its destinations in order",
      status == 200 and order == ["api-test-sheetz", "seed-wilmington"], f"{status} {rows}")

status, _ = request("POST", "/rest/v1/trip_stops", token_a,
                    {"trip_id": trip_id, "place_id": "seed-starbucks-franklin"})
check("user A can add a stop to their trip", status == 201, f"{status}")

# The app's "Add to Trip": add the place if it's new (keeping any existing copy), then link it.
new_stop = {"id": "api-test-coffee", "name": "API Test Coffee", "category": "coffee",
            "latitude": 35.70, "longitude": -78.50, "address": "Garner, NC"}
for attempt in ("adds", "ignores a repeat of"):
    status, body = request("POST", "/rest/v1/places?on_conflict=id", token_a, [new_stop],
                           prefer="resolution=ignore-duplicates")
    check(f"saving a stop {attempt} a place", status == 201, f"{status} {body}")

status, _ = request("POST", "/rest/v1/trip_stops", token_a,
                    [{"trip_id": trip_id, "place_id": "api-test-coffee"}])
check("user A can link the new stop to their trip", status == 201, f"{status}")

status, rows = request("GET", f"/rest/v1/trips?select=trip_stops(places(id))&id=eq.{trip_id}", token_a)
stop_ids = sorted(s["places"]["id"] for s in rows[0]["trip_stops"]) if rows else []
check("stops load back with their trip",
      status == 200 and stop_ids == ["api-test-coffee", "seed-starbucks-franklin"], f"{status} {rows}")

status, _ = request("PATCH", f"/rest/v1/user_settings?user_id=eq.{user_a}", token_a,
                    {"default_max_detour_minutes": 25, "avoid_tolls": True})
check("user A can update their settings", status == 204, f"{status}")

# ── Bad data is rejected ──
status, body = request("PATCH", f"/rest/v1/user_settings?user_id=eq.{user_a}", token_a,
                       {"default_max_detour_minutes": 0})
check("a max detour of 0 minutes is rejected", status == 400, f"{status} {body}")

status, body = request("POST", "/rest/v1/places", token_a,
                       {"id": "api-test-bad", "name": "Bad", "category": "pizza", "latitude": 35, "longitude": -79})
check("an unknown category is rejected", status == 400, f"{status} {body}")

status, body = request("POST", "/rest/v1/rpc/save_trip", token_a, {"trip_name": "Empty", "places": []})
check("a trip with no destinations is rejected", status == 400, f"{status} {body}")

# ── User B tries to get at user A's data ──
status, rows = request("GET", f"/rest/v1/trips?select=*&id=eq.{trip_id}", token_b)
check("user B cannot see user A's trip", status == 200 and rows == [], f"{status} {rows}")

status, rows = request("GET", f"/rest/v1/user_settings?select=*&user_id=eq.{user_a}", token_b)
check("user B cannot see user A's settings", status == 200 and rows == [], f"{status} {rows}")

status, rows = request("PATCH", f"/rest/v1/trips?id=eq.{trip_id}", token_b, {"name": "Hacked"},
                       prefer="return=representation")
check("user B cannot rename user A's trip", status == 200 and rows == [], f"{status} {rows}")

status, rows = request("DELETE", f"/rest/v1/trips?id=eq.{trip_id}", token_b, prefer="return=representation")
check("user B cannot delete user A's trip", status == 200 and rows == [], f"{status} {rows}")

status, body = request("POST", "/rest/v1/trip_waypoints", token_b,
                       {"trip_id": trip_id, "place_id": "seed-asheville", "position": 9})
check("user B cannot add a destination to user A's trip", status in (401, 403), f"{status} {body}")

status, body = request("POST", "/rest/v1/trips", token_b, {"user_id": user_a, "name": "Fake"})
check("user B cannot create a trip owned by user A", status in (401, 403), f"{status} {body}")

status, rows = request("GET", f"/rest/v1/trips?select=name&id=eq.{trip_id}", token_a)
check("user A's trip is unchanged after user B's attempts",
      status == 200 and rows and rows[0]["name"] == "API test: Beach weekend", f"{status} {rows}")

status, rows = request("GET", "/rest/v1/places?select=id&id=eq.api-test-sheetz", token_b)
check("user B can read shared places", status == 200 and len(rows) == 1, f"{status} {rows}")

# ── Signed out ──
for table in ("trips", "places", "user_settings"):
    status, body = request("GET", f"/rest/v1/{table}?select=*")
    check(f"signed-out requests cannot read {table}", status in (401, 403), f"{status} {body}")

status, body = request("POST", "/rest/v1/rpc/save_trip",
                       body={"trip_name": "Signed out", "places": places})
check("signed-out requests cannot save a trip", status in (401, 403), f"{status} {body}")

# ── Clean up ──
if os.environ.get("KEEP_DATA") == "1":
    print(f"\nKEEP_DATA=1: left trip {trip_id} in the database for user {user_a}.")
else:
    status, _ = request("DELETE", f"/rest/v1/trips?id=eq.{trip_id}", token_a)
    status_w, rows = request("GET", f"/rest/v1/trip_waypoints?select=id&trip_id=eq.{trip_id}", token_a)
    check("deleting the trip also deletes its destinations", status == 204 and rows == [], f"{status} {rows}")

passed = sum(results)
print(f"\n{passed}/{len(results)} checks passed.")
print(f"Test users: {user_a}, {user_b} (delete them under Authentication → Users if you want).")
sys.exit(0 if passed == len(results) else 1)
