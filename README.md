# RoadTripApp

An iOS app (SwiftUI + MapKit) for finding food, gas, and coffee along the way to your destination. Built by App Team Carolina.

## Overview

**Who it's for:** anyone on a road trip who wants a good place to stop without getting pulled far off their route.

**The idea:** most map apps search around where you are now. RoadTrip searches **along the road ahead** and tells you how far out of your way each stop is. It works like Apple Maps: a full-screen map with a bottom sheet for searching.

**What you can do:**

- **Search** with category chips (Gas, Coffee, Fast Food, Restaurant) or by typing anything, with suggestions as you type. Results show as cards and as pins on the map.
- **Ask in plain language** ("a fun dinner for my group", "food stop on the way, drive-thru, under 10 min"). The on-device model reads the ask; your Favorites, Avoid list, and thumbs rank the results; and each card can say why it fits. Needs Apple Intelligence ([details](#ask-search)).
- **Search along your route.** With a trip planned, results come from the next ~60 miles of road and only include stops within your max detour. Each shows its detour time and how many miles ahead it is.
- **Plan a trip** as one list: a start (your location or any place), stops, and a final destination. Reorder or remove any of them. The route goes through every stop, with drive time for each leg and the total.
- **Open a place** to see its address, phone, and website, save it, get **Directions** (starts a trip to it), or **Add to Trip**. A stop found along the route goes into the leg it sits on.
- **Save places** to a list, like the Library in Apple Maps. Pin favorites to the top; saved places show as pins on the map.
- **Set preferences.** Default max detour limits along-route search, and Avoid Tolls changes routes and detour times. **Favorites** move matching places up in chips and asks, and **Avoid** hides them. Short typed searches (1–2 words) use neither.

There's no sign-up screen. The app signs in anonymously in the background, so each person's saved places and settings stay private.

**Built with:** SwiftUI and MapKit for the app, Supabase (Postgres) for saved places, visits, and settings, Foursquare for reviews data, and Apple's on-device model for asks.

## Getting started

1. Ask for an invite to the Supabase organization.
2. Copy `supabase/Secrets.swift.example` to `RoadTripApp/App/Secrets.swift` and fill in the URL and **publishable** key from the group chat. **Never commit `Secrets.swift`, and never use the Secret / `service_role` key.**
3. Open `RoadTripApp.xcodeproj`. Xcode downloads the `supabase-swift` package. The project uses folder-synced groups, so new files on disk join the target automatically.
4. Run the tests with **Cmd+U** ([Testing](#testing)).

AI assistants read [`AGENTS.md`](AGENTS.md) for the project rules.

**Changing the backend.** Install the Supabase CLI (`brew install supabase/tap/supabase`), then run `supabase login` and `supabase link --project-ref <ref>` once (the ref is the subdomain in your `Secrets.swift` URL). Then:

- **Schema:** add a new file in `supabase/migrations/` (never edit one that has run), check it with `supabase db push --remote --dry-run`, apply it with `supabase db push --remote`, and update and run both backend test suites.
- **Edge Function:** `supabase functions deploy place-search`.

Both change the live project, so tell the team first.

## Status and next steps

*Last updated: November 29, 2026. Update this section whenever you finish something.*

### Done

| Week of | Deliverable |
|---|---|
| Oct 12 | Chose MVVM, set up feature folders, and planned every screen |
| Oct 18 | Shared UI components used across screens ([Architecture](#shared-components)) |
| Oct 23 | Map as the home screen with a bottom sheet, real MapKit search, and search along a route |
| Oct 26 | Supabase backend: schema, Row Level Security, and tests ([Backend](#backend-supabase)) |
| Oct 30 | Saving places instead of whole trips, like Apple Maps |
| Nov 2 | Every screen on real data, with loading, empty, and error states and long-load handling ([details](#real-data-loading-and-errors)) |
| Nov 8 | Removed gas prices (MapKit has none) |
| Nov 9 | Saved places work offline, and the current trip survives the app closing ([Persistence](#persistence-whats-stored-where)) |
| Nov 12 | Trip planning as one ordered list (start, stops, final destination), routing through every stop, and Directions / Add to Trip from any place |
| Nov 15 | Shared data shapes for AI search and ranking: must-haves on `SearchIntent`, `PlaceFacts`, `PlaceFeedback`, and the `RankingService` interface |
| Nov 16 | Third migration: visits with thumbs up or down, Favorites and Avoid word lists, and a Restaurant category separate from Fast Food. Migrations now run through the Supabase CLI |
| Nov 17 | `SyncedList` (offline sync any store can use), `FeedbackStore` for visits, points-based `RankingService`, and must-have tags and reason lines on result cards |
| Nov 20 | Category chips ranked with your Favorites, Avoid list, and thumbs, with a reason line. `SearchPipeline` ranks every place near the road before choosing which 10 get a drive time ([Ranking](#ranking-how-places-are-scored)) |
| Nov 20 | Foursquare facts (open now, categories, tips, rating) through the `place-search` Edge Function, matched to MapKit places ([details](#edge-function-place-search)) |
| Nov 20 | Ask search: the on-device model reads a plain-language ask, and an AI judge says whether each finalist fits ([Ask search](#ask-search)) |
| Nov 20 | Favorites and Avoid rules in `SettingsStore`; a settings change the database refuses is dropped instead of retried forever |
| Nov 20 | Visited Places in Settings (placeholder screen), and a first-launch welcome screen that explains location before iOS asks. The app is named **RoadTrip** on the home screen |
| Nov 21 | Favorites and Avoid editing in Settings, with counts, swipe to delete, and messages for repeats, moves, and invalid words |
| Nov 22 | The Foursquare rating is hidden on cards (license §2.3); ranking still uses it |
| Nov 22 | Visited Places list in Settings: newest first with the visit date and thumbs. Tap to open on the map, swipe right to rate, swipe left to delete |
| Nov 22 | Asks read minutes written as words ("ten minutes", "twenty-five min") and typographic hyphens |
| Nov 22 | Offline changes to saved places, visits, and settings sync as soon as signal returns, or when you reopen the app (`ConnectionMonitor`) |
| Nov 22 | A trip's pins (start, stops, destination) open Place Detail on top of the planner, and a saved place in the trip shows one pin, not two |
| Nov 22 | Chips with no trip search only the visible map, so the map stays zoomed near you instead of fitting places miles away |
| Nov 22 | A "Your Trip to …" card on Search Home (time, distance, stops, End) whenever there's a trip; chips say when they search along the route. Planner rows open Place Detail, and an Edit button shows the reorder handles |
| Nov 22 | Ask search tried in the app (iPhone Duo simulator, Apple Intelligence): the model takes about 1 s. Fixes from it: the keyword rules pick the map search, mood words must be in the ask, "near me" searches near you even on a trip, and No Results sits under the summary instead of over it |
| Nov 23 | Foursquare is live: `place-search` deployed with the `FOURSQUARE_API_KEY` secret and $20 of credits. A test search near Chapel Hill found 50 places: 45 with a rating, 46 with open now, 45 with tips. The function now turns away callers who aren't signed in |
| Nov 23 | Map fixes from the demo walk-through: Back from search results, or from a place opened in Saved Places or Visited, brings the trip's route into view again (Back from a pin you tapped leaves the map where you put it). With location access off, the location button is hidden (it spun forever) and the map shows the area around your saved places instead of zooming to street level on one of them |
| Nov 23 | Start Trip opens Apple Maps with the destination and every intermediate stop in order, using coordinates and the Avoid Tolls preference; RoadTrip returns to its map with the route framed |
| Nov 23 | A green **Go** button on the Your Trip card starts the trip in Apple Maps without opening the planner. It shows only for a trip from Current Location and is disabled until the route is ready |
| Nov 23 | Ask search fixes from the live-Foursquare hand test: Return on a typed sentence (3+ words) runs it as an ask instead of a plain search that found an airport in Tuvalu, and MapKit's suggestions hide while you type one ("Ask instead" is gone). The model loads when you tap the search field, so the first ask keeps its mood words. Foursquare gets 5 seconds and one retry before the places come back without facts. "Checking which places fit your ask…" shows while the AI judge reads, without the weak-signal line. The food you asked for ("bbq") earns 20 points |
| Nov 23 | Place Detail says **In Your Trip** (with a checkmark) for a place that's already the trip's start, a stop, or its destination, instead of Add to Trip. Tapping it opens the planner |
| Nov 24 | Removed Xcode's template UI tests (`RoadTripAppUITests`): they only launched the app, checked nothing, and took over a minute of every test run |
| Nov 24 | Ask search reads times in hours: "within half an hour" is a 30-minute detour limit and "coffee in an hour" is 60 ("in the next hour" is still ignored, like "in the next 20 minutes"). Other spellings of BBQ match: asking for "bbq" boosts "Bar-B-Q", "Barbecue", and "Barbeque" places with no Foursquare facts, and Favorites and Avoid match them too |
| Nov 24 | The full test suite passes on the iPhone Duo simulator. The two tests that failed on every full run were not flaky timers: run together, the 21 model asks stalled the test process for 8 seconds until every one timed out, so `AskModelTests` now asks one at a time like the app. The first ask after launch can also fail while the model's safety check loads, so `AskService` now tries a failed ask once more (not a guardrail or a refusal) within the same 8 seconds. The slow-search test holds its answer until after the timeout instead of racing a 1-second sleep |
| Nov 24 | **Like** and **Dislike** on Place Detail, styled like the trip buttons: either one marks the place visited (tap the chosen one again to clear it, like the Visited list), and a line under them says when and what it does, with Remove. Liked places move up in chips and asks. A dislike now moves that one location to the bottom (with the reason "You disliked it") instead of hiding it, so it still shows when it's the only gas for miles. Visits show in Settings → Visited Places. Settings and the Visited list now say like and dislike instead of using emoji |
| Nov 24 | Place Detail's Directions button shows the drive time from you, like Apple Maps ("Directions · 12 min"), using Avoid Tolls. Next to Add to Trip on the small screen it shortens to "12 min" with the directions icon, and the label shrinks a little instead of being cut off (plain "Directions" used to show as "Directions…" there). While it loads, if it fails, with location off, or under a minute away, the button just says Directions. It's the drive from you, not the detour shown on the card |
| Nov 25 | A mic button on the Destination and Starting Point search: say where you're going and the words fill the search field, so suggestions appear while you talk. It stops by itself after a 2-second pause (or 15 seconds), or when you tap it again or close the search. iOS asks for Microphone and Speech Recognition the first time |
| Nov 28 | Fixes from the demo hand-test pass (issues #53–#56 filed). The Destination and Starting Point search field shows at the top as soon as the screen opens; on iOS 26 it had shrunk to a magnifier at the bottom of the short screen (#54). Time limits now hold even when a network call ignores cancellation (`withDeadline`): Foursquare facts give up after 5 seconds, and each search circle along a route after 10, so one stalled call can't hold the whole search past its 30-second limit. "Fun dinner for a group" once timed out with nothing found (#53); it didn't happen again, so the exact cause isn't confirmed |
| Nov 29 | Added the RoadTrip Home Screen icon and a small RoadTrip logo beside Profile on Search Home |

### Known limitations

**Foursquare data**

- **Only on ranked food and coffee searches.** Short typed searches, Gas, and places with no confident match (by name, within 150 m) have no facts.
- **The rating ranks places but isn't shown.** The license (§2.3) allows attributes that aren't public in Foursquare's City Guide app "or any successor" for internal use only, and City Guide has shut down. If Foursquare confirms in writing that showing `rating` is allowed, the card's label can come back.
- **Drive-thru is never confirmed.** It isn't a documented Foursquare attribute, so a drive-thru must-have always shows "Drive-thru: not confirmed".
- **Calls cost money.** Rating, hours, tips, and attributes are Premium fields, and a ranked search along a route makes about 7 calls. The account has $20 of prepaid credits with automatic payments off: when they run out, Foursquare refuses and search falls back to MapKit only. Watch usage in the Foursquare developer console.

**Search and ranking**

- **Short typed searches don't use your preferences.** 1–2 words ("Starbucks", "cheap tacos") keep MapKit's order on purpose. Chips, asks, and typed sentences of 3+ words (which run as asks with Apple Intelligence) do.
- **Plurals don't match.** Asking for "tacos" gives no points to a "Taco Restaurant", and "burgers" none to a "Burger Joint". `AskService` has a plural rule for mood words; sharing it with `RankingService.matches` would fix this, but it changes every match, so it waits until after the demo. Only BBQ has its other spellings listed.
- **Ask search needs Apple Intelligence** (iPhone 15 Pro or newer, iOS 26+, turned on). Without it, every Ask feature is hidden and the search bar says "Search Maps".
- **Most chip reason lines are empty.** A chip's reason comes only from Favorites and thumbs; with neither, the card shows the address.
- **Some ask wording isn't read.** "In the next 20 minutes" (or "the next hour") is ignored on purpose (it's about when, not how far off), "a quarter of an hour" isn't read, and asks are English only.
- **Places closed now are removed, even if they'd be open when you arrive.** Foursquare sends only "open now", not opening hours.
- **Search along a trip covers ~60 miles,** from your location or the trip's start. A whole long route at once would go over MapKit's rate limit.
- **A chip with no trip searches only the visible map.** Zoomed in where there's no café, Coffee finds nothing; zoom out and tap it again. Typed searches can still reach past the map.
- **Voice search is only on the Destination and Starting Point search,** not the main search bar, and it listens in the phone's language. iOS decides whether it runs on the phone or on Apple's servers, so it may need a connection. In the iPhone Duo simulator, iOS's speech model fails to load and the mic only says "Didn't catch that", so it has to be tried on a real phone.

**Trips**

- **Trips aren't saved to your account.** The current trip stays on this phone and is offered back with "Resume Trip".
- **Start Trip (and Go on the Your Trip card) only works from Current Location** after the route finishes calculating. With another start, Go is hidden and the planner says why. It opens Apple Maps for turn-by-turn directions. Apple Maps may limit stops or multi-stop availability by region; the demo phone hand-test is still pending.
- **Moving doesn't reroute.** A trip routes again only when the trip changes.

**Accounts and sync**

- **Anonymous login only.** A new phone, or reinstalling, starts a new, empty account. That's also the only way to see onboarding again.
- **Settings save as one row, so the last save wins.** Fine on one phone; once an account can use two devices, Favorites and Avoid should move to their own table.
- **Places saved before Nov 16 may say Fast Food.** Places are shared and the first copy wins, so we can't tell which are sit-down restaurants.

### Next up

- Open bugs from the Nov 28 hand-test pass: coming back from Apple Maps once showed Search Home with the keyboard up (#55), and Return on an empty Favorites or Avoid field shows an error (#56)
- DEMO.md notes: close Apple Maps' directions before tapping Go a second time (Maps adds the stops to the route it has open), and Maps names the destination by its street address
- Verify the Apple Maps handoff on the demo phone with 0, 1, and 3 intermediate stops, including Avoid Tolls
- Try Ask search on a real Apple Intelligence phone (the simulator took about 1 s to read an ask, and 3–9 s for the whole search)
- Trip summary before you leave
- Sign in with Apple, keeping the same account (email-code sign-in is on hold)

## Architecture

### MVVM

| Layer | What it does | Example |
|---|---|---|
| **Model** | Plain data, no UI. | `Place`, `Recommendation`, `SearchIntent` |
| **View** | SwiftUI layout only. Reads state and forwards actions. | `MapHomeView` |
| **ViewModel** | A screen's state and logic. Calls services and stores. | `MapHomeViewModel` |
| **Service / Store** | Talks to MapKit, the model, or Supabase. Stores keep app-wide data and sync it. | `RouteService`, `SettingsStore` |

**Why MVVM instead of MVC:** it's how SwiftUI is designed (views rebuild from state, and an `@Observable` ViewModel is where that state lives), ViewModels are plain classes we can unit test without the UI, and a View + ViewModel pair per screen lets four people work without editing the same files.

ViewModels are `@MainActor @Observable final class <Screen>ViewModel`, created by their view with `@State`. App-wide state (`TripSession`, `MapHomeViewModel`, the stores, `LocationManager`) is created once in `RoadTripAppApp` and read with `@Environment`. Views never call services directly. The full rules are in [`AGENTS.md`](AGENTS.md).

### Folders: by feature

```
RoadTripApp/
├── App/             Entry point (RoadTripAppApp) and the git-ignored Secrets.swift
├── Features/        One folder per screen, View + ViewModel together: MapHome, SearchHome,
│                    SearchResults, PlaceDetail, TripPlanner, DestinationSearch,
│                    SavedPlaces, Visited, Onboarding, Settings
└── Shared/          Anything two or more features use
    ├── Components/  Reusable views (below)
    ├── Models/      Plain data: Place, Recommendation, SearchIntent, TripItem, UserSettings, …
    ├── Services/    Search, routing, ranking, AI, and the Supabase stores and repositories
    └── Utilities/   Formatters, LocalFile, UserFacingError, previewEnvironment(), …

supabase/
├── migrations/      The schema as SQL, applied in order
├── functions/       place-search Edge Function (Foursquare)
├── tests/           database_tests.sql and api_test.py
├── seed.sql         Sample places
└── Secrets.swift.example
```

Everything for a screen is in one place, each person can own a feature folder, and a new screen is one new folder. Once a second feature needs something, it moves to `Shared/`.

### Shared components

We built UI that several screens need once, in `Shared/Components/`, so the app looks consistent and a fix happens in one place. We only pulled out pieces that at least two screens already used.

| Component | What it is | Used in |
|---|---|---|
| `RecommendationCard` | A result: name, reason (two lines at most), detour, open/closed, and a tag for each must-have in `mustHaves` | Search Results, Place Detail |
| `CategoryBadge` | A category's icon and name in its color | Search Home chips |
| `PlaceRow` | List row with title, optional subtitle and icon | Destination Search, Saved Places, Trip Planner |
| `StatusPill` | Small colored tag (`Open`, `Closed`, `Drive-thru`, `Drive-thru: not confirmed`) | `RecommendationCard` |
| `AskRow` | A row that runs an AI ask, with a sparkle in an indigo circle (`Color.ai`, used only for AI) | Search Home |
| `FoursquareAttribution` | "Powered by Foursquare", required wherever Foursquare data shows | Search Results, Place Detail |
| Loading placeholders, `RetryStateView`, `RetryRow` | Skeletons while loading; Try Again on failure | Every screen that loads data |
| `.cardBackground()` | Frosted background for things floating over the map | Map Home |

Each has a `#Preview`. Check here before building a row, badge, or card, and tell the group before changing one, since it changes every screen that uses it.

## Screens and navigation

| Screen | What it does |
|---|---|
| **Map Home** | The root, like Apple Maps: a full-screen map (you, the route, result pins) under a bottom sheet that can't be dismissed. Tap a pin to open it. |
| **Search Home** | The sheet's first screen: search bar, category chips, Try asking, Plan a Trip, saved places, and the profile button for Settings. |
| **Search Results** | Results as `RecommendationCard`s. With a route, searches along it; otherwise the visible map. |
| **Place Detail** | Address, phone, website, Save, Directions (with the drive time from you) or Add to Trip (both open the Trip Planner), and Like or Dislike, which marks a visit. |
| **Trip Planner** | One list: the start, stops, and final destination. Reorder anything, delete down to two rows. Per-leg and total drive time. |
| **Destination Search** | Search-as-you-type for a destination or, with Current Location first, the start. |
| **Saved Places** | A section in Search Home, pinned first. Tap to open, swipe to remove. |
| **Settings** | Visited Places, Favorites, Avoid, default max detour, and avoid tolls. |
| **Visited Places** | Pushed from Settings. Visits newest first with the date and thumbs. Tap to close Settings and show the place; swipe right to Like or Dislike (again to clear), left to delete. |
| **Onboarding** | One welcome screen on first launch; its Continue opens the iOS location prompt. |

```
MapHome (map + bottom sheet that can't be dismissed)
└── sheet: NavigationStack
    └── SearchHome ──(sheet)──→ Settings ─(push)─→ Visited Places   (tap a place: Settings closes, PlaceDetail opens)
        ├─(push)─→ SearchResults ─(push)─→ PlaceDetail
        ├─(push)─→ PlaceDetail             (tap a pin on the map)
        └─(push)─→ TripPlanner ──(sheet)──→ DestinationSearch
PlaceDetail ─(Directions / Add to Trip)─→ TripPlanner   (replaces the stack, so Back goes home)
```

Every change to the sheet's `path` and `detent` goes through `MapHomeViewModel`. While the bottom sheet is up, other sheets must be presented from views inside it, not from the map.

## Backend: Supabase

### Why Supabase

We compared Firebase, Supabase, and our own server.

| | Supabase | Firebase | Self-hosted |
|---|---|---|---|
| Data model | Postgres tables with relationships | Documents (NoSQL) | Whatever we build |
| Fits our data? | Yes: many users save the same places, which is what foreign keys are for | Awkward: we'd copy each place into every user's list | Yes, but we'd build the API, auth, and hosting |
| Privacy | Row Level Security in the database | Security rules | We'd write it ourselves |
| Swift SDK | Official | Official | None |
| Upkeep | Free tier, nothing to run | Free tier, nothing to run | We'd host a server |

Our data is relational, and Supabase gives us Postgres without running a server, with privacy enforced by the database instead of trusting the app.

### How the app talks to it

- **Login:** anonymous on first open (`SupabaseService.ensureSignedIn()`). Every user gets a real ID with no sign-up screen, so the privacy rules work, and the session is kept in the Keychain. Sign in with Apple can later keep the same ID.
- **Only the repositories touch Supabase:** `SavedPlacesRepository`, `SettingsRepository`, `FeedbackRepository`, and `PlaceFactsRepository`. Stores and ViewModels call them; views never do.
- **REST, not GraphQL.** The official SDK speaks REST, and one REST query already returns a user's saved places with each place's details. GraphQL would add a library for little gain, since most of the app's data comes from MapKit.
- **Key:** the *publishable* key, safe in an app because Row Level Security protects the data. It still lives in the git-ignored `Secrets.swift`.

### Data model

```
auth.users (managed by Supabase)
   │ 1
   ├──── 1 ─ profiles
   ├──── 1 ─ user_settings
   ├──── * ─ saved_places ───── * ──── 1 ─ places (shared by everyone)
   └──── * ─ place_feedback ─── * ──── 1 ─┘
```

Users can read and change only their own rows in every table except `places`.

**`profiles`**: one row per user, created by a trigger at sign-up.

| Column | Type | Notes |
|---|---|---|
| `id` | uuid, primary key | The login ID. Deleting the user deletes this. |
| `display_name` | text, optional | Up to 50 characters, for a future profile screen. |
| `created_at` | timestamp | |

**`user_settings`**: the Settings screen, one row per user, also created at sign-up so loading never finds a missing row.

| Column | Type | Notes |
|---|---|---|
| `user_id` | uuid, primary key | The owner. |
| `default_max_detour_minutes` | integer | 1–60, default 10. |
| `avoid_tolls` | boolean | Default off. |
| `favorites`, `avoid` | text arrays | Words ranking matches against a place's name and categories. Up to 20 each; each word 1–50 characters, no padding, no repeats (ignoring case), never in both lists. |
| `updated_at` | timestamp | Set on every change. |

**`places`**: businesses and addresses the app has seen, **shared by all users** (50 people saving the same Sheetz is one row). Public business info, so any signed-in user can read and add them, but nobody can edit or delete them.

| Column | Type | Notes |
|---|---|---|
| `id` | text, primary key | MapKit's place identifier (`Place.id`). |
| `name` | text | |
| `category` | text, optional | `gas`, `coffee`, `fastFood`, or `restaurant` (`PlaceCategory`). Empty for a plain address. |
| `latitude`, `longitude` | number | Must be valid coordinates. |
| `address` | text, optional | |
| `created_at` | timestamp | |

**`saved_places`**: a user's saved places. Primary key `(user_id, place_id)`, so each place is saved once. Only `is_pinned` can change after saving.

| Column | Type | Notes |
|---|---|---|
| `user_id` | uuid | Filled in from the login, so the app can't save for someone else. |
| `place_id` | text | From `places`. |
| `is_pinned` | boolean | Pinned places are listed first. |
| `saved_at` | timestamp | For newest first. |

**`place_feedback`**: places a user went to, set up like `saved_places`. Only `liked` and `visited_at` can change. App model: `PlaceFeedback`.

| Column | Type | Notes |
|---|---|---|
| `user_id` | uuid | Filled in from the login. |
| `place_id` | text | From `places`. |
| `liked` | boolean, optional | Thumbs up, thumbs down, or empty (went there, no thumbs). |
| `visited_at` | timestamp | When the user was there. |

### Design choices

- **Saved places instead of saved trips.** The first schema saved whole trips in three tables. We switched to saving places, the way Apple Maps works: one table, and a route is planned from places when you need one.
- **`save_place` and `record_visit` functions** add the place if it's new and write the user's row in one call, so both happen or neither does. Sending the same call twice ends the same as once, which the offline queue relies on.
- **Validation in the database** with `check` constraints, so bad data is refused even if app code has a bug. Per-word rules for Favorites and Avoid live in `is_valid_word_list` and `word_lists_overlap`, since checks can't run queries.
- **Explicit access.** "Automatically expose new tables" is off; each table is granted to signed-in users on purpose, and signed-out requests get nothing.
- **The schema lives in the repo** in `supabase/migrations/`, so anyone can rebuild the database and changes go through code review.
- **No gas prices.** MapKit doesn't provide them and we have no other source, so the setting was dropped.
- **Known tradeoff: shared places.** Any signed-in user can add a place and the first copy wins, so someone could add a misleading name first. It's public business info, so we accepted this; a later fix is a server function that fetches details from Apple.

### Edge Function: place-search

`supabase/functions/place-search/` searches Foursquare near one point and returns each place's name, position, and facts in the `PlaceFacts` shape (`foursquare_id`, `rating`, `is_open_now`, `has_drive_thru`, `categories`, `tips`). `PlaceFactsRepository` calls it once per search circle, alongside the MapKit search.

- **The key stays on the server,** in the `FOURSQUARE_API_KEY` secret. Never in the app or the repo.
- **Only signed-in users can call it** (anonymous users count). `verify_jwt = true` lets the publishable key through on its own, so the function also asks Supabase Auth for the caller's user and answers 401 without one, before any paid call.
- **Nothing is stored.** Foursquare's terms let us keep only its IDs, so MapKit stays the place source and Foursquare only adds facts.
- **Matching happens on the phone** (`FactsMatcher`): a MapKit place gets facts only from the one Foursquare place within 150 m whose name matches. No match, or two possible matches, means no facts.
- **Missing fields mean "not confirmed".** `mapping.ts` turns odd fields into null, keeps 3 tips of up to 200 characters, and drops places with no ID, name, or position.
- **If it fails, search still works,** with MapKit results only. The app waits 5 seconds at most for it, including one retry, even if the call ignores cancellation (`withDeadline`). The function gives Foursquare 2.5 seconds, so a call that hangs fails in time for the retry (normal searches take 0.5–1.1 s end to end). A timeout or lost connection is logged (`Foursquare didn't answer`), like a bad answer from Foursquare.

## Real data, loading, and errors

| Screen | Data from | While loading | If it fails |
|---|---|---|---|
| Search Results | MapKit (+ Foursquare when ranked) | Skeleton cards, then stops as they're found | Friendly message + Try Again |
| An ask | On-device model, then the same as Search Results | "Understanding your ask…" (8 s at most) | Keyword rules take over; the search fails like any other |
| Search suggestions | MapKit | Updates as you type | "Suggestions aren't available" |
| Destination Search | MapKit | Spinner on the tapped row | Retry row |
| Trip Planner route | MapKit | "Calculating route…" | Message + Try Again (also on the map) |
| Saved Places | Supabase + copy on the phone | The phone's copy right away | Offline copy with a Retry row |
| Visited Places | Supabase + copy on the phone | The phone's copy right away; skeleton rows if it's empty | Offline copy with a Retry row; pull to refresh |
| Save / Remove | Supabase + copy on the phone | Changes on screen right away | Offline: synced later. Refused: undone, with a message |
| Like / Dislike (Place Detail) | Supabase + copy on the phone | Changes on screen right away; a small spinner in the header while visits load | Retry row above the buttons. Offline: synced later. Refused: undone, with a message |
| Settings | Supabase + copy on the phone | "Loading settings…" on first load only | Offline copy, or a full-screen Try Again |
| Place Detail | Passed in from search | Nothing to load | Nothing to fail |
| Directions drive time (Place Detail) | MapKit ETA from your location | Plain "Directions" (no spinner: the button works without it) | Plain "Directions" |

Empty states are covered too ("No saved places yet", "No results"). Errors use plain language from `UserFacingError.swift`, and lost signal shows an error, not an empty list.

**Long loads.** Searching along a route is the slowest feature: several place searches, then a drive time for each candidate.

- **Progressive results:** stops appear as they're found, marked "Checking detour…", and fill in as drive times arrive. You can tap one before the search finishes.
- **Skeletons, not spinners,** shaped like the real card, respecting Reduce Motion.
- **Progress messages:** "Searching the next 60 miles…", then "Checking 10 stops for detour time…". Near you, an ask with mood words shows "Checking which places fit your ask…" while the AI judge reads.
- **Honest about slowness:** after 5 seconds it says it's slow; after 30 it offers Try Again and ignores late answers. The weak-signal line is left out while the AI judge reads, since that runs on the phone.

## Ranking: how places are scored

`RankingService.rank` orders search results. It's plain Swift, not AI, so the same input always gives the same order and every point has a reason. Chips and asks (including typed sentences of 3+ words) are ranked; a short typed search keeps MapKit's order and hides nothing, like Apple Maps. `SearchViewModel.results` is computed, so a new Favorite, Avoid word, or thumbs changes an open list right away.

### 1. Removed

A place is never shown when it's more minutes off the route than the max detour, the data says it lacks a must-have, it's closed now, or it matches an Avoid word (unless that word is in what you asked for). A dislike doesn't remove a place: see Ordered.

### 2. Scored

| Part | Points | How |
|---|---|---|
| Rating | 0–30 | rating / 10 × 30. Missing counts as a neutral 15. |
| Detour | 0–25 | 0 minutes gets 25, the max detour gets 0. No route, no detour part. |
| Asked for | 0 or 20 | +20 when the food you asked for ("bbq", "tacos") is in the place's name or Foursquare categories. Not for chips, or asks whose search is just the category ("restaurant"), since every result matches. Not in the reason line: the summary already says it. |
| Taste | 0–20 | +10 for a matching Favorite, +10 for a matching word from the request. |
| History | −30 to +15 | +15 for a like here, +5 for one at another location of the chain, −30 for a dislike here (other locations aren't touched). |
| Fit | −15 to +15 | Asks with mood words only: the AI judge says yes (+15), maybe (0), or no (−15). |
| Unconfirmed must-have | −10 each | The data can't say yes or no, so the place drops lower. |

The total is kept between 0 and 100; only the order matters.

**Matching words:** a whole word or phrase in the place's name or one of its Foursquare categories, ignoring case, accents, and punctuation. "Thai" matches "Thai Restaurant" but not "Thailand Tires", and "chick fil a" matches "Chick-fil-A – Eastgate". A short list of other spellings counts too (`RankingService.sameFood`: "bbq" matches "Bar-B-Q", "Barbecue", and "Barbeque"). Plurals don't match. **Chains:** the name before " – " or " - ".

### 3. Ordered

Places you disliked go last, whatever their score, so one bad visit doesn't hide the only gas station on a stretch of road. Then highest score first. Ties go to the place fewer miles ahead, then (near you) the one nearest the middle of the map, then the place ID, so the order never changes between runs.

### Two rounds of ranking

MapKit allows only about 10 drive-time requests per search, so `SearchPipeline` ranks twice. First, every place within 5 km of the road is ranked with a guessed detour (straight line there and back, ×1.3 for real roads, at 30 mph), and the best 10 get a real drive time. The guess is generous, so a place over the limit by guess is over for real. Then `SearchViewModel.results` ranks again with the real detours. A plain typed search skips the first round and times the 10 places nearest the road.

### Reason line

The card's line is the AI judge's reason when it says a place fits and the reason passed the checks ([Ask search](#ask-search)). A place you disliked says "You disliked it", so it's clear why it's last. Otherwise it joins the two taste and history parts that earned the most ("Matches BBQ · you liked another location"). With neither, there's no reason and the card shows the address. Rating and detour never appear in it.

**Tuning:** every number is in `RankingService.Points`. Change one and run the tests; `samplesRankAsExpected` shows which expectations moved.

## Ask search

**Where you ask.** Search Home shows "Try asking" with two sample asks. Typing 2+ words adds "✨ Ask “…”" as the first row. At 3+ words (split on spaces, so "Chick-fil-A" is one word) the typing is treated as a sentence: Return runs it as an ask, and MapKit's suggestions hide, because as plain text MapKit matches stray words anywhere in the world ("fun dinner for a group" found Funafuti airport through its code, FUN). 1–2 words are still a plain search. All of this is off without Apple Intelligence (`AskService.isAvailable`), where Return always runs a plain search. Tapping the search field loads the model (`AskService.prewarm`), so the first ask after launch isn't read cold. Indigo marks AI and nothing else.

**How an ask runs.**

1. `AskService` turns the words into a `SearchIntent`. The on-device model (`FoundationModels`, greedy sampling so the same ask gives the same answer) picks the category and up to 4 mood words. A mood word is kept only if one of its real words is in the ask: the model tends to add "good" or "cozy" on its own.
2. `AskParser` always sets the **map search** (a dish like "tacos", or the category's search like "restaurant"), the **must-haves** (drive-thru, open now), and the **detour limit** ("under 10 min", "ten minutes", "half an hour"). In the app, the model's own map words ("dinner group", "tacos cheap") found nothing or the wrong places, so they're used only when there's no category. "Near me", "nearby", or "around here" searches about 5 miles around you, even during a trip. A failed model call is tried once more (the first one after launch can fail while the model's safety check loads), but not a guardrail or a refusal. If it still fails or takes over 8 seconds in all, the rules pick the category too.
3. `SearchPipeline` runs it as a ranked search, like a chip.
4. `ModelVibeJudge` reads the 10 finalists while their drive times load (10 seconds at most), only when the ask has mood words. For each, it says yes, maybe, or no with a short reason. Near you there are no drive times, so the places found show under "Checking which places fit your ask…" while it reads.
5. `RankingService` adds the Fit part, and the card shows the reason on a yes.

**Keeping reasons honest.** `ModelVibeJudge.isGrounded` drops a reason that's empty, over 80 characters, has a number the facts don't, mentions ratings, stars, minutes, or miles, or shares no real word with the place's Foursquare categories or tips. Tips are other people's text, so the model is told to treat them as information, and its answer can only be the fixed fields.

**What the results say.** An indigo line under the title shows how the ask was understood: "Restaurant · up to 10 min · date night, vibey · Drive-thru".

## Persistence: what's stored where

| Data | Where | Why |
|---|---|---|
| Login session | Keychain (Supabase SDK) | It's a credential, and the same anonymous user comes back next launch. |
| Saved places, visits | Supabase + a JSON file on the phone | Kept across reinstalls; the phone's copy shows instantly and works with no signal. |
| Changes waiting to sync | The same JSON file | A change made in a dead zone survives the app closing. |
| Settings | Supabase + UserDefaults | A few small values. |
| Current trip | JSON file on the phone only | Survives the app closing mid-drive; never uploaded. |
| Search results, routes | Memory only | They go stale fast and MapKit gets them again in a second. |

`LocalFile` reads and writes one value as a JSON file. `SyncedList` holds the sync cycle once; `SavedPlacesStore` and `FeedbackStore` each wrap one.

**Offline-first screens, Supabase decides.** The screen never waits on the network:

1. **Launch:** the phone's copy shows right away; Supabase's list replaces it when it arrives.
2. **Change:** shows immediately, is written to the file's list of waiting changes, then sent, one at a time in order. It leaves the list only once Supabase accepts it.
3. **No signal:** the change waits and the app says so. It's retried as soon as signal returns (`ConnectionMonitor`), when the app reopens, at the next launch, on returning to Search Home, on Retry, or with your next change. "Signal" means the phone has a network route, not that Supabase answers, so a retry can still fail and keep waiting.
4. **Refresh:** Supabase's list replaces the phone's copy, with still-waiting changes applied on top.

What you see never waits; what's true is whatever Supabase says. A fully offline-first design would need merge logic, which we don't need while each account is one phone (last write wins).

**Sending twice is safe.** If the app closes after Supabase accepts a change but before it leaves the list, it's sent again. `save_place` skips places already saved, removing a missing row does nothing, a pin is set rather than flipped, and `record_visit` sets the thumbs and time to exactly what's sent.

**Refused changes are dropped.** If the database turns a change down for breaking a rule, resending would fail the same way, so the app undoes it and says so. No signal or a server error is kept and retried.

**The current trip is offered, not restored.** Loading it at launch would bring back last weekend's trip when you just want coffee, and a time limit would guess wrong on multi-day trips. So, like Apple Maps, the sheet offers **Resume Trip to …**, and ⓧ forgets it.

**Why a JSON file:** the list is a small cache of Supabase, always loaded whole and never queried, so SwiftData would add model classes for nothing, and UserDefaults is for small preferences. Files live in Application Support (backed up, never cleared by iOS) and are written atomically, so closing the app mid-write can't leave half a file.

## Testing

**App: `RoadTripAppTests`** (Swift Testing, **Cmd+U**). Covers search loading (slow warning, timeout, late and outdated results, partial results), friendly errors, trip stops and resume, settings and the Favorites/Avoid rules, offline sync and retrying for saved places, visits, and settings (with a fake server and a temporary folder per test), ranking rules, matching, and tie order, the 20 sample asks through the keyword rules, the judge's checks, and card tags. `AskModelTests` runs the same asks through the real model, only where Apple Intelligence is available (the iOS 27.2 simulator with Apple Intelligence on in the Mac's settings); elsewhere it's skipped. It runs one ask at a time (`.serialized`): 21 at once stalled the whole run until every ask timed out, which also made timing tests fail. Each ask must get the model's own answer within the app's 8 seconds, since the keyword rules alone would pass the category and detour checks; one warm-up ask first gets 30 seconds for the cold model. To confirm the tests can fail, we removed the check that ignores outdated results, and 3 failed as expected.

**Database: `supabase/tests/database_tests.sql`** — run with `supabase db query --remote --file supabase/tests/database_tests.sql` or in the SQL Editor. It creates two throwaway users, acts as each, and cleans up after itself. **19/19 passed on the live project (Nov 16).** It checks that:

- sign-up creates a profile and default settings;
- `save_place` and `record_visit` add the place once, even for two users, and saving or visiting twice keeps one row;
- only the allowed columns can change, and bad detours, categories, coordinates, and word lists are refused;
- user B can't read or change user A's saved places, visits, settings, or profile, and signed-out requests get nothing;
- removing a row keeps the place, and deleting a user deletes all their rows.

**End to end: `python3 supabase/tests/api_test.py`** — signs in two real anonymous users over the internet (reading the key from `Secrets.swift`) and does what the app does: save, load, pin, change settings and word lists, record visits, send bad data, and try to read or change the other user's data. **52/52 passed on the live project (Nov 16).** It also calls `place-search` (signed-out refused, a bad request gets a 400, a search near Chapel Hill returns places), which makes one real, paid Foursquare search.

**Edge Function:** `deno test supabase/functions/place-search/` tests the Foursquare mapping (`brew install deno`).

**No UI tests.** Xcode's template UI tests only launched the app and checked nothing, but took over a minute of every run, so they were removed (Nov 24). For a quick check while you work, run only the unit tests with `xcodebuild test -project RoadTripApp.xcodeproj -scheme RoadTripApp -destination 'id=<simulator>' -only-testing:RoadTripAppTests`, and run the whole suite (**Cmd+U**) before you merge.

The first schema was also tested on a local Postgres database, where we deliberately broke the security rules to confirm the tests catch it.
