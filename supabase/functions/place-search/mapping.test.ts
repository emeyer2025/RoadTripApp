// Run from the repo root: deno test supabase/functions/place-search/
import { assertEquals } from "jsr:@std/assert@1";
import { toPlace, toRequest } from "./mapping.ts";

// Shaped like a Place Search result with every field we ask for. The values are made up.
const fullPlace = {
  fsq_place_id: "fsq-smoky-pig",
  name: "Smoky Pig BBQ",
  latitude: 35.91,
  longitude: -79.05,
  categories: [{ fsq_category_id: "abc", name: "BBQ Joint" }, { name: "Southern Food Restaurant" }],
  rating: 8.7,
  hours: { display: "Mon-Sun 11:00-21:00", open_now: true },
  tips: [{ text: "  Get the brisket  " }, { text: "Big tables out back" }, { text: "Cash only" }, { text: "Fourth tip" }],
  attributes: { outdoor_seating: true, restroom: true },
};

Deno.test("a full place keeps every fact", () => {
  assertEquals(toPlace(fullPlace), {
    name: "Smoky Pig BBQ",
    latitude: 35.91,
    longitude: -79.05,
    facts: {
      foursquare_id: "fsq-smoky-pig",
      rating: 8.7,
      is_open_now: true,
      has_drive_thru: null, // not in Foursquare's attributes
      categories: ["BBQ Joint", "Southern Food Restaurant"],
      tips: ["Get the brisket", "Big tables out back", "Cash only"], // trimmed, first 3
    },
  });
});

Deno.test("missing fields mean not confirmed", () => {
  const place = toPlace({ fsq_place_id: "fsq-1", name: "Joe's", latitude: 35, longitude: -79 });
  assertEquals(place?.facts, {
    foursquare_id: "fsq-1",
    rating: null,
    is_open_now: null,
    has_drive_thru: null,
    categories: [],
    tips: [],
  });
});

Deno.test("odd values are dropped, not guessed", () => {
  const place = toPlace({
    ...fullPlace,
    rating: 14,
    hours: { open_now: "yes" },
    categories: [null, { name: "" }, { name: "Diner" }],
    tips: [{ text: "" }, { nope: true }, "plain text"],
  });
  assertEquals(place?.facts.rating, null);
  assertEquals(place?.facts.is_open_now, null);
  assertEquals(place?.facts.categories, ["Diner"]);
  assertEquals(place?.facts.tips, []);
});

Deno.test("a drive-thru attribute is read if Foursquare ever sends one", () => {
  assertEquals(toPlace({ ...fullPlace, attributes: { drive_through: true } })?.facts.has_drive_thru, true);
  assertEquals(toPlace({ ...fullPlace, attributes: { drive_thru: false } })?.facts.has_drive_thru, false);
});

Deno.test("a long tip is cut to 200 characters", () => {
  const tip = toPlace({ ...fullPlace, tips: [{ text: "a".repeat(500) }] })?.facts.tips[0] ?? "";
  assertEquals(tip.length, 200);
  assertEquals(tip.endsWith("…"), true);
});

Deno.test("a place with no ID, name, or position is left out", () => {
  assertEquals(toPlace({ ...fullPlace, fsq_place_id: undefined }), null);
  assertEquals(toPlace({ ...fullPlace, name: "" }), null);
  assertEquals(toPlace({ ...fullPlace, latitude: "35.9" }), null);
  assertEquals(toPlace(null), null);
});

Deno.test("a good request passes, with the radius rounded", () => {
  assertEquals(toRequest({ query: " restaurant ", latitude: 35.9, longitude: -79.0, radius: 8000.4 }),
               { query: "restaurant", latitude: 35.9, longitude: -79.0, radius: 8000 });
});

Deno.test("bad requests are refused", () => {
  const good = { query: "coffee", latitude: 35.9, longitude: -79.0, radius: 8000 };
  for (const bad of [
    null,
    { ...good, query: "" },
    { ...good, query: "x".repeat(101) },
    { ...good, latitude: 95 },
    { ...good, longitude: -200 },
    { ...good, radius: 0 },
    { ...good, radius: 100_001 },
    { ...good, radius: "8000" },
  ]) {
    assertEquals(toRequest(bad), null);
  }
});
