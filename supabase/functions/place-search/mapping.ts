// Turns Foursquare's answer into what the app reads, and checks what the app sends.
// Every field can be missing. A missing one becomes null or an empty list ("not confirmed"), never a guess.

// The same JSON keys as PlaceFacts in the app.
export interface PlaceFactsJSON {
  foursquare_id: string;
  rating: number | null;
  is_open_now: boolean | null;
  has_drive_thru: boolean | null;
  categories: string[];
  tips: string[];
}

// Where the place is, so the app can match it to a MapKit place, and its facts.
export interface FoundPlace {
  name: string;
  latitude: number;
  longitude: number;
  facts: PlaceFactsJSON;
}

export interface SearchRequest {
  query: string;
  latitude: number;
  longitude: number;
  radius: number;
}

const MAX_TIPS = 3;
const MAX_TIP_LENGTH = 200;
const MAX_QUERY_LENGTH = 100;
const MAX_RADIUS = 100_000; // Foursquare's limit, in meters

// The app's request, or null when it isn't one we should send to Foursquare.
export function toRequest(raw: unknown): SearchRequest | null {
  if (typeof raw !== "object" || raw === null) return null;
  const { query, latitude, longitude, radius } = raw as Record<string, unknown>;
  if (typeof query !== "string") return null;
  const trimmed = query.trim();
  if (trimmed.length === 0 || trimmed.length > MAX_QUERY_LENGTH) return null;
  if (typeof latitude !== "number" || latitude < -90 || latitude > 90) return null;
  if (typeof longitude !== "number" || longitude < -180 || longitude > 180) return null;
  if (typeof radius !== "number" || radius < 1 || radius > MAX_RADIUS) return null;
  return { query: trimmed, latitude, longitude, radius: Math.round(radius) };
}

// A place with no ID, name, or position can't be matched, so it's left out.
export function toPlace(raw: unknown): FoundPlace | null {
  if (typeof raw !== "object" || raw === null) return null;
  const place = raw as Record<string, unknown>;
  const { fsq_place_id: id, name, latitude, longitude } = place;
  if (typeof id !== "string" || id.length === 0) return null;
  if (typeof name !== "string" || name.length === 0) return null;
  if (typeof latitude !== "number" || typeof longitude !== "number") return null;
  return {
    name,
    latitude,
    longitude,
    facts: {
      foursquare_id: id,
      rating: rating(place.rating),
      is_open_now: openNow(place.hours),
      has_drive_thru: driveThru(place.attributes),
      categories: categories(place.categories),
      tips: tips(place.tips),
    },
  };
}

function rating(value: unknown): number | null {
  return typeof value === "number" && value >= 0 && value <= 10 ? value : null;
}

function openNow(hours: unknown): boolean | null {
  if (typeof hours !== "object" || hours === null) return null;
  const open = (hours as Record<string, unknown>).open_now;
  return typeof open === "boolean" ? open : null;
}

// Drive-thru isn't in Foursquare's documented attributes. Read it anyway, under the names it would
// likely use, so it starts working if Foursquare adds it.
function driveThru(attributes: unknown): boolean | null {
  if (typeof attributes !== "object" || attributes === null) return null;
  for (const key of ["drive_through", "drive_thru"]) {
    const value = (attributes as Record<string, unknown>)[key];
    if (typeof value === "boolean") return value;
  }
  return null;
}

function categories(value: unknown): string[] {
  if (!Array.isArray(value)) return [];
  return value
    .map((category) => (typeof category === "object" && category !== null ? category.name : null))
    .filter((name): name is string => typeof name === "string" && name.length > 0);
}

// The first few, trimmed and cut short, so the on-device model gets small, readable facts.
function tips(value: unknown): string[] {
  if (!Array.isArray(value)) return [];
  return value
    .map((tip) => (typeof tip === "object" && tip !== null && typeof tip.text === "string" ? tip.text.trim() : ""))
    .filter((text) => text.length > 0)
    .slice(0, MAX_TIPS)
    .map((text) => (text.length > MAX_TIP_LENGTH ? text.slice(0, MAX_TIP_LENGTH - 1).trimEnd() + "…" : text));
}
