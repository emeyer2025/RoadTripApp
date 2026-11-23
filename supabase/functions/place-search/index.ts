// place-search: Foursquare places near one point, with the facts the app ranks with (rating, open now,
// categories, tips). The app matches them to its MapKit places by name and distance.
//
// The Foursquare key lives only in the FOURSQUARE_API_KEY secret; the app never sees it.
// Only signed-in users can call this (isSignedIn below), since every call spends paid credits.
// Nothing here is stored: Foursquare's terms let us keep only its IDs.

import { toPlace, toRequest } from "./mapping.ts";

const SEARCH_URL = "https://places-api.foursquare.com/places/search";
const API_VERSION = "2025-06-17";
// Rating, hours, tips, and attributes are Premium fields: they cost more per call than the rest.
const FIELDS = "fsq_place_id,name,latitude,longitude,categories,rating,hours,tips,attributes";
const LIMIT = "50"; // Foursquare's most per search
// The app gives facts 5 s for two tries. A Foursquare that hangs must fail fast enough to leave the
// retry time: 2.5 s here plus ~0.3 s of sign-in check leaves ~2 s. Normal searches took 0.5-1.1 s
// end to end on Nov 23.
const FOURSQUARE_TIMEOUT_MS = 2_500;
const AUTH_TIMEOUT_MS = 3_000;

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "Use POST." }, 405);
  if (!(await isSignedIn(req))) return json({ error: "Sign in first." }, 401);

  const key = Deno.env.get("FOURSQUARE_API_KEY");
  if (!key) return json({ error: "The reviews service isn't set up." }, 500);

  const search = toRequest(await req.json().catch(() => null));
  if (!search) return json({ error: "Send a query, latitude, longitude, and radius in meters." }, 400);

  const url = new URL(SEARCH_URL);
  url.search = new URLSearchParams({
    query: search.query,
    ll: `${search.latitude},${search.longitude}`,
    radius: String(search.radius),
    limit: LIMIT,
    fields: FIELDS,
  }).toString();

  let response: Response;
  try {
    response = await fetch(url, {
      headers: { Authorization: `Bearer ${key}`, "X-Places-Api-Version": API_VERSION, Accept: "application/json" },
      signal: AbortSignal.timeout(FOURSQUARE_TIMEOUT_MS),
    });
  } catch (error) {
    // A timeout or lost connection. Logged like a bad answer below, so the dashboard shows both.
    console.error(`Foursquare didn't answer: ${error}`);
    return json({ error: "Foursquare didn't answer." }, 502);
  }
  if (!response.ok) {
    // Logged for the dashboard; the app only needs to know it failed.
    console.error(`Foursquare answered ${response.status}: ${await response.text().catch(() => "")}`);
    return json({ error: "Foursquare couldn't search right now." }, 502);
  }

  const body = await response.json().catch(() => null);
  const results: unknown[] = Array.isArray(body?.results) ? body.results : [];
  return json({ places: results.map(toPlace).filter((place) => place !== null) });
});

// verify_jwt lets the publishable key through with no user, so check for a signed-in user here.
// Anonymous app users count as signed in.
async function isSignedIn(req: Request): Promise<boolean> {
  const auth = req.headers.get("Authorization");
  const apikey = req.headers.get("apikey");
  if (!auth || !apikey) return false;
  try {
    const response = await fetch(`${Deno.env.get("SUPABASE_URL")}/auth/v1/user`, {
      headers: { Authorization: auth, apikey },
      signal: AbortSignal.timeout(AUTH_TIMEOUT_MS),
    });
    return response.ok;
  } catch {
    return false;
  }
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}
