# RoadTripApp

An iOS app (SwiftUI + MapKit) for finding food, gas, and other stops along the way to your destination. Built by App Team Carolina.

## Architecture: MVVM

We use **Model–View–ViewModel (MVVM)**.

| Layer | What it does | Example |
|---|---|---|
| **Model** | Plain data. No UI, no logic beyond simple helpers. | `Place`, `Recommendation`, `Trip`, `SearchIntent` |
| **View** | SwiftUI layout only. Reads state from its ViewModel and forwards user actions to it. | `MapHomeView` |
| **ViewModel** | Holds a screen's state and logic. Calls services, transforms models into what the view shows. | `MapHomeViewModel` |
| **Service** | Talks to the outside world (MapKit search, directions, location). Shared by any ViewModel. | `RouteService`, `PlaceSearchService` |

### Why MVVM instead of MVC

- **It's how SwiftUI is designed.** SwiftUI views are lightweight and rebuild whenever state changes. That state has to live somewhere, and an `@Observable` ViewModel is the natural home for it. In MVC, the SwiftUI view ends up acting as both View and Controller, which gets messy.
- **Testable.** ViewModels are plain Swift classes with no UI, so we can unit test logic (filtering stops, building search requests) without running the app.
- **Easier to split across 4 people.** Screens with their own logic are a View + ViewModel pair, so two people rarely edit the same file.

### Conventions

- ViewModels are `@MainActor @Observable final class`, named `<Screen>ViewModel`.
- A View creates its ViewModel with `@State private var viewModel = ...`.
  - Exception: state that several screens share (`LocationManager`, `TripSession`, `MapHomeViewModel`) is created once in `RoadTripAppApp` and read with `@Environment`.
- Views never call services directly. They go through the ViewModel.
- Small reusable pieces of UI (like `RecommendationCard`) are just Views with no ViewModel. They take the data they display as input.

## How files are grouped: by feature

```
RoadTripApp/
├── App/                       App entry point
│   ├── RoadTripAppApp.swift
│   └── Secrets.swift          Supabase URL + key (git-ignored, see Backend setup)
├── Features/                  One folder per screen (View + ViewModel together)
│   ├── MapHome/               Root: full-screen map + the bottom sheet
│   ├── SearchHome/            Sheet's first screen: search bar, chips, saved trips
│   ├── SearchResults/         List of results for a search or chip
│   ├── PlaceDetail/           Info for one place, add to trip, directions
│   ├── TripPlanner/           Add, reorder, and remove destinations
│   ├── DestinationSearch/     Search-as-you-type for a destination
│   ├── SavedTrips/            Saved trips section in the sheet
│   └── Settings/              App-wide preferences
└── Shared/                    Used by more than one feature
    ├── Components/            Reusable views: RecommendationCard, CategoryBadge,
    │                          PlaceRow, StatusPill, .cardBackground(),
    │                          loading placeholders, retry views
    ├── Models/                Place, PlaceCategory, Recommendation, RouteFit,
    │                          SearchIntent, Trip, UserSettings, Waypoint
    ├── Services/              TripSession, RouteService, PlaceSearchService,
    │                          RecommendationService, SearchCompleter, LocationManager,
    │                          SupabaseService, TripRepository, SettingsRepository,
    │                          SettingsStore
    └── Utilities/             Formatters (travel time, distance, gas price), RouteGeometry,
                               UserFacingError, previewEnvironment()

supabase/                      Backend (see "Backend: Supabase" below)
├── migrations/                The database schema, as SQL
├── seed.sql                   Sample places
├── tests/                     database_tests.sql (SQL Editor), api_test.py (end-to-end)
└── Secrets.swift.example      Template for App/Secrets.swift
```

We group **by feature** rather than by layer (one big `Views/` folder, one big `ViewModels/` folder) because:

- Everything for a screen is in one place, so you don't have to jump between folders to work on it.
- Each team member can **own a feature folder**, which keeps merge conflicts low.
- Adding a new screen means adding one new folder.

**Rule of thumb:** if something is only used by one feature, it lives in that feature's folder. Once a second feature needs it, move it to `Shared/`. Reusable views go in `Shared/Components/`.

The Xcode project uses folder-synced groups, so folders on disk show up in Xcode automatically. No need to drag files into the project.

## Implementation strategy: shared components

We implemented our views using a **shared component** approach. Before building out each screen, we looked for UI that more than one screen needed and built those pieces once in `Shared/Components/`. Then each team member built their screens out of them.

### Why

While building the first screens, we found the same UI showing up in several places:

- A stop category's icon and color appeared on the stop card, the filters list, and the map.
- The same "name + gray subtitle" row appeared in destination search, saved trips, and the trip planner.
- Drive-time and distance formatting lived inside the planner's ViewModel, but the map, saved trips, and stop detail all need it too.

Building each screen separately would have meant four people writing four slightly different versions of the same row, so the app wouldn't look consistent, and every fix would need to be made in several files. With shared components, a change happens in one place and every screen picks it up.

We didn't build a large component library up front. We only pulled out pieces that **at least two screens already use**, so we didn't spend time on components nobody needed.

### Shared components

| Component | What it is | Used in |
|---|---|---|
| `RecommendationCard` | Summary of a result: name, reason, detour, price, open/closed | Search Results, Place Detail |
| `CategoryBadge` | A category's icon and name in its color | Search Home chips (and anywhere a category is shown) |
| `PlaceRow` | List row with title, optional subtitle, optional icon | Destination Search, Saved Trips, Trip Planner |
| `StatusPill` | Small colored tag (`Open`, `Closed`, `$2.94/gal`) | `RecommendationCard` |
| `.cardBackground()` | Frosted background for things floating over the map | Map Home (route error banner) |
| `Formatters` | Travel time, distance, and gas price text | Trip Planner, `StatusPill` |

Each component has a `#Preview`, so you can see it in Xcode's canvas without running the app.

### Team rules

- **Need a row, badge, or card?** Check `Shared/Components/` first.
- **Building something new that another screen will also need?** Add it to `Shared/Components/` with a preview.
- **Changing an existing component?** Tell the group first, since it changes every screen that uses it.

## Backend: Supabase

### Why Supabase

We compared Firebase, Supabase, and running our own server, and chose **Supabase**.

| | Supabase | Firebase | Self-hosted |
|---|---|---|---|
| Data model | Postgres tables with relationships | Documents in collections (NoSQL) | Whatever we build |
| Fits our data? | Yes. A trip has an ordered list of places, and the same place shows up in many trips. Those relationships are what tables and foreign keys are for. | Awkward. We'd copy each place into every trip that uses it, or join documents in app code. | Yes, but we'd have to build the API, auth, and hosting ourselves. |
| Privacy | Row Level Security: the database itself refuses to show one user another user's rows | Security rules (similar idea, different language) | We'd write and secure it ourselves |
| Swift support | Official `supabase-swift` SDK | Official SDK | None |
| Testing | SQL Editor and Table Editor in the dashboard | Console | Our own tools |
| Cost / upkeep | Free tier, nothing to run | Free tier, nothing to run | We'd host and maintain a server |

Our data is relational, so a relational database fits it best. Supabase gives us one without having to run a server, and Row Level Security lets us enforce privacy in the database instead of trusting the app.

### How the app talks to it

- **Login:** the app signs in **anonymously** the first time it opens (`SupabaseService.ensureSignedIn()`). Every user gets a real account ID with no sign-up screen, so all the privacy rules work. The session is saved in the Keychain, so it's the same user next launch. Upgrading to Sign in with Apple later keeps the same ID.
- **Reading and writing:** `TripRepository` and `SettingsRepository` in `Shared/Services/` are the only files that talk to Supabase. ViewModels call them; views never do.
- **API style: REST.** The app uses Supabase's auto-generated REST API through the official Swift SDK. We compared it with GraphQL and stayed with REST. GraphQL's biggest advantage is getting nested data in one request, and our REST query already gets a trip, its destinations, and their places in one call. The SDK supports REST directly, while GraphQL would add another library or hand-written requests. Most of the app's data also comes from MapKit, so GraphQL would only affect trips and settings.
- **Key:** the app uses the project's *publishable* key, which is safe to ship in an app because Row Level Security protects the data. It still lives in the git-ignored `App/Secrets.swift`, not in the repo.

### Data model

```
auth.users (managed by Supabase)
   │ 1
   ├──── 1 ─ profiles
   ├──── 1 ─ user_settings
   └──── * ─ trips ─┬─ * ─ trip_waypoints ─ * ──┐
                    └─ * ─ trip_stops ───── * ──┴── 1 ─ places (shared by everyone)
```

### Tables

**`profiles`**: one row per user.
| Column | Type | Notes |
|---|---|---|
| `id` | uuid, primary key | Same as the user's login ID. Deleting the user deletes this. |
| `display_name` | text, optional | Up to 50 characters. For a future profile screen. |
| `created_at` | timestamp | |

Created automatically by a database trigger when someone signs up, so the app never has to. Users can read and edit only their own.

**`user_settings`**: what the Settings screen shows, one row per user.
| Column | Type | Notes |
|---|---|---|
| `user_id` | uuid, primary key | The owner. |
| `default_max_detour_minutes` | integer | 1–60, default 10. The database rejects anything outside that range. |
| `show_gas_prices` | boolean | Default on. |
| `avoid_tolls` | boolean | Default off. |
| `updated_at` | timestamp | Set automatically on every change. |

Also created by the sign-up trigger with default values, so loading settings never finds a missing row. We kept settings separate from `profiles` because they change often and belong to a different screen.

**`places`**: gas stations, coffee shops, restaurants, and plain addresses the app has seen.
| Column | Type | Notes |
|---|---|---|
| `id` | text, primary key | MapKit's place identifier, the same as `Place.id` in the app. |
| `name` | text | |
| `category` | text, optional | `gas`, `coffee`, or `fastFood` (matches `PlaceCategory`). Empty for a plain address. Anything else is rejected. |
| `latitude`, `longitude` | number | Must be valid coordinates. |
| `address` | text, optional | |
| `created_at` | timestamp | |

Places are **shared across all users**. If 50 people save a trip through the same Sheetz, it's one row. They hold only public business info, so any signed-in user can read them and add new ones, but nobody can edit or delete them through the app.

**`trips`**: a user's saved trips.
| Column | Type | Notes |
|---|---|---|
| `id` | uuid, primary key | Generated by the database. |
| `user_id` | uuid | The owner. Filled in automatically from the login, so the app can't save a trip as someone else. |
| `name` | text | 1–100 characters. |
| `created_at`, `updated_at` | timestamp | |

Users can only see, edit, and delete their own trips. Deleting a trip deletes its waypoints and stops.

**`trip_waypoints`**: the destinations of a trip, in driving order.
| Column | Type | Notes |
|---|---|---|
| `id` | uuid, primary key | |
| `trip_id` | uuid | The trip it belongs to. |
| `place_id` | text | The place, from `places`. |
| `position` | integer | 0 = first destination. Two waypoints in one trip can't share a position. |

This is a separate table, not a list stored inside `trips`, because the order matters and the planner lets you reorder. A `position` column makes the order explicit and easy to change. It mirrors `TripSession.waypoints` in the app.

**`trip_stops`**: places a user tapped "Add to Trip" on (gas, coffee, food along the way).
| Column | Type | Notes |
|---|---|---|
| `trip_id` | uuid | Part of the primary key. |
| `place_id` | text | Part of the primary key, so a place can only be added to a trip once. |
| `added_at` | timestamp | |

We kept these separate from waypoints because they mean different things: waypoints are where you're going, in order; stops are quick detours you picked from recommendations, with no order.

### Other design choices

- **`save_trip` database function.** Saving a trip writes to three tables. Doing that as one function call means it all succeeds or nothing is saved, so there are no half-saved trips. It runs with the caller's permissions, so the privacy rules still apply.
- **Validation in the database.** Ranges, allowed categories, and required fields are enforced by the database with `check` constraints, so bad data is rejected even if app code has a bug.
- **Explicit access.** We turned off Supabase's "automatically expose new tables" setting. Each table is granted to signed-in users on purpose, and signed-out requests can't read anything.
- **Known tradeoff: shared places.** Because any signed-in user can add a place, and the first copy of a place wins, someone could in theory add a place with a misleading name before anyone else saves it. Place data is public business info, so we accepted this for now. A later fix is to have a server function fetch place details from Apple instead of trusting the app.
- **The schema lives in the repo** as `supabase/migrations/…_initial_schema.sql`, so anyone can rebuild the database from scratch and changes show up in code review.

### Testing

We tested the backend three ways.

**1. Local test database (before touching the real project).** We ran the migration, seed, and tests on a throwaway local Postgres database, with a small stand-in for Supabase's login system. To check the tests can actually catch problems, we deliberately broke the security rules (turned off Row Level Security on `trips`, let anyone read settings, let anyone add waypoints). The tests failed each time with the right message ("user B can see 2 of user A's trips"), then passed again once the rules were restored.

**2. `supabase/tests/database_tests.sql`: in the Supabase SQL Editor.** It creates two throwaway users, acts as each one the same way the app's requests do, and runs 13 checks:

| # | Check | Result |
|---|---|---|
| 1 | Sign-up creates a profile and default settings | ✅ |
| 2 | `save_trip` saves the trip, its places, and the destination order | ✅ |
| 3 | A place used by two trips is stored once | ✅ |
| 4 | `save_trip` rejects a trip with no destinations | ✅ |
| 5 | A stop can be added to a trip only once | ✅ |
| 6 | Invalid detour, category, and coordinates are rejected; valid settings save | ✅ |
| 7 | User B can't read user A's trips, waypoints, stops, settings, or profile | ✅ |
| 8 | User B can't edit, delete, or add to user A's data | ✅ |
| 9 | Places are readable by every signed-in user | ✅ |
| 10 | Signed-out requests can't read any table | ✅ |
| 11 | User A's data is unchanged after user B's attempts | ✅ |
| 12 | Deleting a trip deletes its waypoints and stops | ✅ |
| 13 | Deleting a user deletes their profile, settings, and trips | ✅ |

**Result on our live Supabase project: 13/13 passed.**

It cleans up after itself, and if any check fails, nothing it created is kept.

**3. `supabase/tests/api_test.py`: end to end over the internet.** This signs in two real anonymous users through Supabase's API and does what the app does: save trips, load them, update settings, and try to read or change the other user's data. It also checks that signed-out requests are refused. Run it with `python3 supabase/tests/api_test.py`.

**Result on our live Supabase project: 27/27 passed.** The checks cover:

- **Sign-up:** two anonymous users sign in, and each gets a profile and default settings automatically.
- **Normal use:** user A saves a trip with two destinations, loads it back in the right order, adds stops (including a brand-new place, and repeating it safely), loads them back, and changes their settings.
- **Bad data:** a 0-minute detour, an unknown category, and a trip with no destinations are all rejected with an error.
- **Privacy:** user B gets nothing back when reading user A's trip or settings. User B's attempts to rename or delete user A's trip, add a destination to it, or create a trip in user A's name all fail, and user A's trip is unchanged afterward.
- **Signed out:** requests with no login are refused for `trips`, `places`, and `user_settings`, and can't call `save_trip`.
- **Cleanup:** deleting the trip also deletes its destinations.

**4. Looking at the database.** After running the API test with `KEEP_DATA=1`, we checked each table in the dashboard's **Table Editor**:

- **`trips`:** one row, "API test: Beach weekend", owned by the test user.
- **`trip_waypoints`:** two rows for that trip: position 0 is API Test Sheetz and position 1 is Wilmington.
- **`trip_stops`:** the stops added to that trip, such as Starbucks – Franklin St.
- **`places`:** the 6 seed places plus the API test places. Wilmington appears once, even though both the seed data and the trip use it.
- **`profiles` and `user_settings`:** one row per test user, created by the sign-up trigger. The users who changed their settings show `default_max_detour_minutes = 25` and `avoid_tolls = true`, and `updated_at` was set automatically.
- **Authentication → Users:** the anonymous test users, matching the IDs the script printed.

### Setup for teammates

1. Ask for an invite to the Supabase organization.
2. Copy `supabase/Secrets.swift.example` to `RoadTripApp/App/Secrets.swift` and fill in the URL and publishable key (Project Settings → API Keys). Get the values from the group chat. **Never use the Secret / `service_role` key.**
3. Open the project in Xcode. It downloads the `supabase-swift` package automatically.
4. **Changing the schema?** Add a new file in `supabase/migrations/` (don't edit the old one), run it in the SQL Editor, and update `database_tests.sql`.

## Real data, loading, and errors

Every screen now shows real data and has a planned answer for "still loading" and "something went wrong."

| Screen | Data comes from | While loading | If it fails |
|---|---|---|---|
| Search Results | MapKit | Skeleton cards, then stops appear as they're found | Friendly message + Try Again |
| Tapping a suggestion | MapKit | Opens Search Results right away with skeletons | Friendly message + Try Again |
| Search suggestions | MapKit | Updates as you type | "Suggestions aren't available" message |
| Destination Search | MapKit | Spinner on the row you tapped | Retry row |
| Trip Planner route | MapKit | "Calculating route…" | Message + Try Again (also on the map) |
| Saved Trips | Supabase + copy on the phone | Skeleton rows on first load, small spinner on refresh | Offline copy, or Retry row if there's no copy |
| Save Trip | Supabase | "Saving…" with a spinner | Message + Try Again, and your trip name is kept |
| Settings | Supabase + copy on the phone | "Loading settings…" on first load | Offline copy, or a full-screen Try Again |
| Place Detail | MapKit (address, phone, website) | Passed in from search, so nothing to load | Nothing to fail |

Empty states are covered too: "No saved trips yet" and "No results."

### Long load times

Searching along a route is our slowest feature. It makes several place searches, then a drive-time request for each candidate. We handle that wait in a few ways:

- **Progressive results.** Stops appear as soon as they're found, marked "Checking detour…", and fill in as each drive time comes back. Stops that turn out to be too far off the route drop out. The user can tap a result before the whole search finishes.
- **Skeletons instead of spinners.** Gray placeholders match the shape of the real card, so the layout doesn't jump. They respect the iPhone's Reduce Motion setting.
- **Progress messages.** The screen says what it's doing: "Searching the next 60 miles…", then "Checking 10 stops for detour time…".
- **Honest about slowness.** After 5 seconds the screen says it's taking longer than usual. After 30 seconds it stops waiting and offers Try Again. An answer that arrives after that is ignored.
- **Works in dead zones.** Road trips lose signal. Saved trips and settings keep a copy on the phone, so they appear instantly and still work offline. Settings changed offline sync the next time the app connects.

We also stopped treating lost signal as "no results." If every lookup fails, the app now shows an error instead of an empty list. Error messages are written in plain language in `UserFacingError.swift`.

### Settings that now do something

- **Default max detour** limits along-route search.
- **Avoid tolls** changes planned routes and detour times.
- **Show gas prices** controls the price tag. MapKit doesn't provide gas prices, so no live prices appear yet.

### Testing

`RoadTripAppTests` covers the slow warning, the timeout, late and outdated results being ignored, partial results, friendly errors, reopening a saved trip, stops, and the phone copy of settings. To confirm the tests can fail, we removed the check that ignores outdated results, and 3 tests failed as expected.

## Views (brainstorm)

| Screen | Purpose | Status |
|---|---|---|
| **Map Home** | Root screen, like Apple Maps. Full-screen map (you, the route, result pins) under a bottom sheet that can't be dismissed. Tap a pin to open its detail in the sheet. | Working |
| **Search Home** | The sheet's first screen: search bar, category chips, "Plan a Trip", saved trips, profile button for Settings. Typing shows suggestions. | Working |
| **Search Results** | Results for a search or chip, as `RecommendationCard`s. With a route planned, searches along it (detour + miles ahead); otherwise searches the visible map. | Working |
| **Place Detail** | Address, phone, website, "Add to Trip", "Directions in Apple Maps". | Working |
| **Trip Planner** | Pushed inside the sheet. Starts from current location; add, reorder, and delete destinations. Shows per-leg and total drive time. | Working |
| **Destination Search** | Sheet with autocomplete search for a destination using `SearchCompleter`. If a suggestion matches several places, you pick one. | Working |
| **Saved Trips** | Section in Search Home. Tap to reopen in the planner, swipe to delete. | Working |
| **Settings** | Sheet from the profile button. Default max detour, show gas prices, avoid tolls. | Working |

### Navigation flow

```
MapHome (map + bottom sheet that can't be dismissed)
└── sheet: NavigationStack
    └── SearchHome ──(sheet)──→ Settings
        ├─(push)─→ SearchResults ─(push)─→ PlaceDetail
        ├─(push)─→ PlaceDetail             (tap a pin on the map)
        └─(push)─→ TripPlanner ──(sheet)──→ DestinationSearch
```

While the bottom sheet is up, other sheets have to be presented from views inside it, not from the map.

### Ideas for later
- Stop list view (scrollable alternative to the map)
- Trip summary/itinerary before you leave
- Onboarding + location permission explainer

## Suggested work split (4 people)

| Person | Features |
|---|---|
| 1 | TripPlanner + DestinationSearch |
| 2 | MapHome (route drawing, real stops along the route) |
| 3 | SearchHome + SearchResults + PlaceDetail |
| 4 | SavedTrips (SwiftData persistence) + Settings |

Shared models and services are changed with a heads-up in the group chat, since everyone depends on them.
