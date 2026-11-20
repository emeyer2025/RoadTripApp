#!/usr/bin/env python3
"""End-to-end test of the RoadTripApp backend through Supabase's API, the same way the app talks to it.

Run from the repo root:
    python3 supabase/tests/api_test.py

Reads the project URL and publishable key from RoadTripApp/App/Secrets.swift
(or the SUPABASE_URL and SUPABASE_KEY environment variables). Needs only Python 3.

It signs in two anonymous test users, then checks that sign-up creates their rows,
that places save, load, and pin correctly, that favorites and avoid lists save, that visits
record with a thumbs up, down, or none, that each user can only see and change their own
data, that bad data is rejected, and that the place-search Edge Function answers only
signed-in users. It removes the saved places and visits it creates at
the end. Set KEEP_DATA=1 to leave them in the database so you can look at them.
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
      and rows[0]["default_max_detour_minutes"] == 10
      and rows[0]["favorites"] == [] and rows[0]["avoid"] == [], f"{status} {rows}")

status, rows = request("GET", "/rest/v1/profiles?select=*", token_a)
check("sign-up creates a profile", status == 200 and len(rows) == 1 and rows[0]["id"] == user_a, f"{status} {rows}")

# ── User A saves places ──
sheetz = {"id": "api-test-sheetz", "name": "API Test Sheetz", "category": "gas",
          "latitude": 35.80, "longitude": -78.60, "address": "Raleigh, NC"}
wilmington = {"id": "seed-wilmington", "name": "Wilmington", "category": None,
              "latitude": 34.2257, "longitude": -77.9447, "address": "Wilmington, NC"}
OK = (200, 204)   # Supabase answers a function that returns nothing with one or the other


diner = {"id": "api-test-diner", "name": "API Test Diner", "category": "restaurant",
         "latitude": 35.91, "longitude": -79.05, "address": "Chapel Hill, NC"}


def save_place(token, place):
    """Calls save_place the way the app does. Returns the HTTP status."""
    status, _ = request("POST", "/rest/v1/rpc/save_place", token, {"place": place})
    return status


def record_visit(token, place, liked=None, visited_at=None):
    """Calls record_visit the way the app will. Returns the HTTP status."""
    params = {"place": place, "liked": liked}
    if visited_at:
        params["visited_at"] = visited_at
    status, _ = request("POST", "/rest/v1/rpc/record_visit", token, params)
    return status


statuses = [save_place(token_a, sheetz), save_place(token_a, wilmington)]
check("user A can save two places with save_place", all(s in OK for s in statuses), f"{statuses}")

status, rows = request("GET", "/rest/v1/saved_places?select=is_pinned,places(id,name)", token_a)
ids = sorted(r["places"]["id"] for r in rows) if status == 200 else []
check("user A can load their saved places with each place's details",
      ids == ["api-test-sheetz", "seed-wilmington"], f"{status} {rows}")

status = save_place(token_a, sheetz)
_, rows = request("GET", "/rest/v1/saved_places?select=place_id", token_a)
check("saving a place again doesn't add a second row", status in OK and len(rows) == 2, f"{status} {rows}")

status, rows = request("PATCH", "/rest/v1/saved_places?place_id=eq.api-test-sheetz", token_a,
                       {"is_pinned": True}, prefer="return=representation")
check("user A can pin a saved place", status == 200 and len(rows) == 1 and rows[0]["is_pinned"], f"{status} {rows}")

status, body = request("PATCH", "/rest/v1/saved_places?place_id=eq.api-test-sheetz", token_a,
                       {"place_id": "seed-asheville"})
check("a saved place can't be switched to a different place", status in (401, 403), f"{status} {body}")

status, _ = request("PATCH", f"/rest/v1/user_settings?user_id=eq.{user_a}", token_a,
                    {"default_max_detour_minutes": 25, "avoid_tolls": True})
check("user A can update their settings", status == 204, f"{status}")

# ── Bad data is rejected ──
status, body = request("PATCH", f"/rest/v1/user_settings?user_id=eq.{user_a}", token_a,
                       {"default_max_detour_minutes": 0})
check("a max detour of 0 minutes is rejected", status == 400, f"{status} {body}")

status = save_place(token_a, {**sheetz, "id": "api-test-bad", "category": "pizza"})
check("an unknown category is rejected", status == 400, f"{status}")

status = save_place(token_a, {**sheetz, "id": "api-test-bad", "latitude": 95})
check("a latitude of 95 is rejected", status == 400, f"{status}")

# ── Favorites and avoid ──
settings_a = f"/rest/v1/user_settings?user_id=eq.{user_a}"
taste = {"favorites": ["BBQ", "Thai", "Chick-fil-A"], "avoid": ["Sushi"]}
status, _ = request("PATCH", settings_a, token_a, taste)
_, rows = request("GET", "/rest/v1/user_settings?select=favorites,avoid", token_a)
check("user A can save favorites and avoid", status == 204 and rows == [taste], f"{status} {rows}")

twenty = [f"Word {i}" for i in range(1, 21)]
status, _ = request("PATCH", settings_a, token_a, {"favorites": twenty})
check("20 favorites are allowed", status == 204, f"{status}")
request("PATCH", settings_a, token_a, {"favorites": taste["favorites"]})

bad_lists = {"21 words": twenty + ["Word 21"], "an empty word": [""], "a blank word": ["   "],
             "spaces around a word": [" BBQ "], "a 51-character word": ["x" * 51], "a null": [None],
             "the same word twice, ignoring case": ["BBQ", "bbq"], "a word that's also in avoid": ["sushi"]}
for label, words in bad_lists.items():
    status, body = request("PATCH", settings_a, token_a, {"favorites": words})
    check(f"favorites with {label} are rejected", status == 400, f"{status} {body}")
status, body = request("PATCH", settings_a, token_a, {"avoid": twenty + ["Word 21"]})
check("21 avoid words are rejected", status == 400, f"{status} {body}")

# ── Visits ──
statuses = [record_visit(token_a, sheetz), record_visit(token_a, diner, visited_at="2026-11-01T12:00:00+00:00")]
status, rows = request("GET", "/rest/v1/place_feedback?select=liked,visited_at,places(id,category)&order=place_id",
                       token_a)
check("user A can record visits with record_visit, with no thumbs yet",
      all(s in OK for s in statuses) and status == 200
      and [r["places"]["id"] for r in rows] == ["api-test-diner", "api-test-sheetz"]
      and all(r["liked"] is None for r in rows), f"{statuses} {status} {rows}")
check("record_visit adds a new restaurant and keeps the visit time it's given",
      status == 200 and bool(rows) and rows[0]["places"]["category"] == "restaurant"
      and rows[0]["visited_at"].startswith("2026-11-01T12:00:00"), f"{rows}")

for liked in (True, False, None):
    status = record_visit(token_a, sheetz, liked)
    _, rows = request("GET", "/rest/v1/place_feedback?select=liked&place_id=eq.api-test-sheetz", token_a)
    check(f"recording a visit again sets liked to {liked}, still one row",
          status in OK and rows == [{"liked": liked}], f"{status} {rows}")

status, rows = request("PATCH", "/rest/v1/place_feedback?place_id=eq.api-test-sheetz", token_a,
                       {"liked": True}, prefer="return=representation")
check("user A can give a visit a thumbs up directly",
      status == 200 and len(rows) == 1 and rows[0]["liked"] is True, f"{status} {rows}")

status, body = request("PATCH", "/rest/v1/place_feedback?place_id=eq.api-test-sheetz", token_a,
                       {"place_id": "seed-asheville"})
check("a visit can't be switched to a different place", status in (401, 403), f"{status} {body}")

# ── User B tries to get at user A's data ──
status, rows = request("GET", f"/rest/v1/saved_places?select=*&user_id=eq.{user_a}", token_b)
check("user B cannot see user A's saved places", status == 200 and rows == [], f"{status} {rows}")

status, rows = request("GET", f"/rest/v1/user_settings?select=*&user_id=eq.{user_a}", token_b)
check("user B cannot see user A's settings", status == 200 and rows == [], f"{status} {rows}")

status, rows = request("PATCH", f"/rest/v1/saved_places?user_id=eq.{user_a}", token_b,
                       {"is_pinned": False}, prefer="return=representation")
check("user B cannot unpin user A's saved place", status == 200 and rows == [], f"{status} {rows}")

status, rows = request("DELETE", f"/rest/v1/saved_places?user_id=eq.{user_a}", token_b,
                       prefer="return=representation")
check("user B cannot remove user A's saved places", status == 200 and rows == [], f"{status} {rows}")

status, body = request("POST", "/rest/v1/saved_places", token_b, {"user_id": user_a, "place_id": "seed-asheville"})
check("user B cannot save a place for user A", status in (401, 403), f"{status} {body}")

status, rows = request("GET", f"/rest/v1/place_feedback?select=*&user_id=eq.{user_a}", token_b)
check("user B cannot see user A's visits", status == 200 and rows == [], f"{status} {rows}")

status, rows = request("PATCH", f"/rest/v1/place_feedback?user_id=eq.{user_a}", token_b,
                       {"liked": False}, prefer="return=representation")
check("user B cannot change user A's thumbs", status == 200 and rows == [], f"{status} {rows}")

status, rows = request("DELETE", f"/rest/v1/place_feedback?user_id=eq.{user_a}", token_b,
                       prefer="return=representation")
check("user B cannot remove user A's visits", status == 200 and rows == [], f"{status} {rows}")

status, body = request("POST", "/rest/v1/place_feedback", token_b, {"user_id": user_a, "place_id": "seed-asheville"})
check("user B cannot record a visit for user A", status in (401, 403), f"{status} {body}")

status, rows = request("PATCH", settings_a, token_b, {"favorites": []}, prefer="return=representation")
check("user B cannot change user A's favorites", status == 200 and rows == [], f"{status} {rows}")

status, rows = request("GET", "/rest/v1/saved_places?select=place_id,is_pinned", token_a)
pinned = [r["place_id"] for r in rows if r["is_pinned"]] if status == 200 else None
check("user A's saved places are unchanged after user B's attempts",
      status == 200 and len(rows) == 2 and pinned == ["api-test-sheetz"], f"{status} {rows}")

status, rows = request("GET", "/rest/v1/place_feedback?select=place_id,liked", token_a)
liked = [r["place_id"] for r in rows if r["liked"]] if status == 200 else None
_, settings = request("GET", "/rest/v1/user_settings?select=favorites,avoid", token_a)
check("user A's visits and favorites are unchanged after user B's attempts",
      status == 200 and len(rows) == 2 and liked == ["api-test-sheetz"] and settings == [taste],
      f"{status} {rows} {settings}")

status = save_place(token_b, sheetz)
_, rows = request("GET", "/rest/v1/places?select=id&id=eq.api-test-sheetz", token_b)
check("user B can save a place user A added, and it's stored once", status in OK and len(rows) == 1, f"{status} {rows}")

status = record_visit(token_b, sheetz, False)
_, rows = request("GET", "/rest/v1/place_feedback?select=user_id,liked", token_b)
check("user B can record their own visit with a thumbs down",
      status in OK and rows == [{"user_id": user_b, "liked": False}], f"{status} {rows}")

# ── Signed out ──
for table in ("saved_places", "places", "user_settings", "place_feedback"):
    status, body = request("GET", f"/rest/v1/{table}?select=*")
    check(f"signed-out requests cannot read {table}", status in (401, 403), f"{status} {body}")

status = save_place(None, sheetz)
check("signed-out requests cannot save a place", status in (401, 403), f"{status}")

status = record_visit(None, sheetz)
check("signed-out requests cannot record a visit", status in (401, 403), f"{status}")

# ── place-search Edge Function (Foursquare) ──
# Chapel Hill, NC. This makes one real (paid) Foursquare search.
search = {"query": "restaurant", "latitude": 35.9132, "longitude": -79.0558, "radius": 3000}
status, body = request("POST", "/functions/v1/place-search", body=search)
check("signed-out requests cannot call place-search", status == 401, f"{status} {body}")

status, body = request("POST", "/functions/v1/place-search", token_a, body={**search, "radius": 0})
check("place-search refuses a bad request", status == 400, f"{status} {body}")

status, body = request("POST", "/functions/v1/place-search", token_a, body=search)
places = (body or {}).get("places") if isinstance(body, dict) else None
check("place-search finds restaurants for a signed-in user", status == 200 and isinstance(places, list) and len(places) > 0,
      f"{status} {body}")
if places:
    facts = [p["facts"] for p in places]
    check("each place has a Foursquare ID, a position, and its facts",
          all(p["facts"]["foursquare_id"] and isinstance(p["latitude"], (int, float)) for p in places), f"{places[0]}")
    # Not pass/fail: what Foursquare actually sends decides what the app can show.
    print(f"      {len(places)} places: {sum(f['rating'] is not None for f in facts)} with a rating, "
          f"{sum(f['is_open_now'] is not None for f in facts)} with open now, "
          f"{sum(bool(f['tips']) for f in facts)} with tips, "
          f"{sum(f['has_drive_thru'] is not None for f in facts)} with drive-thru")

# ── Clean up ──
if os.environ.get("KEEP_DATA") == "1":
    print(f"\nKEEP_DATA=1: left the saved places and visits in the database for users {user_a} and {user_b}.")
else:
    status, _ = request("DELETE", "/rest/v1/saved_places?place_id=eq.api-test-sheetz", token_a)
    _, rows = request("GET", "/rest/v1/places?select=id&id=eq.api-test-sheetz", token_a)
    check("removing a saved place keeps the place itself", status == 204 and len(rows) == 1, f"{status} {rows}")
    status, _ = request("DELETE", "/rest/v1/place_feedback?place_id=eq.api-test-diner", token_a)
    _, rows = request("GET", "/rest/v1/places?select=id&id=eq.api-test-diner", token_a)
    check("removing a visit keeps the place itself", status == 204 and len(rows) == 1, f"{status} {rows}")
    for token, user in ((token_a, user_a), (token_b, user_b)):
        request("DELETE", f"/rest/v1/saved_places?user_id=eq.{user}", token)
        request("DELETE", f"/rest/v1/place_feedback?user_id=eq.{user}", token)

passed = sum(results)
print(f"\n{passed}/{len(results)} checks passed.")
print(f"Test users: {user_a}, {user_b} (delete them under Authentication → Users if you want).")
sys.exit(0 if passed == len(results) else 1)
