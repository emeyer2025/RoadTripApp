# RoadTripApp

An iOS app (SwiftUI + MapKit) for finding food, gas, and other stops along the way to your destination. Built by App Team Carolina.

## Overview

**Who it's for:** anyone on a road trip who wants to find a good place to stop without getting pulled far off their route.

**The idea:** most map apps search around where you are now. RoadTripApp searches **along the road ahead** and tells you how far out of your way each stop is. It works like Apple Maps: a full-screen map with a bottom sheet for searching.

**What you can do:**

- **Search** with category chips (Gas, Coffee, Fast Food, Restaurant) or by typing anything, with suggestions as you type. Results show as cards and as pins on the map.
- **Ask in plain language** ("a fun dinner for my group", "food stop on the way, drive-thru, under 10 min"). The on-device model reads the ask, your Favorites, Avoid list, and thumbs rank the results, and each card can say why it fits. Needs Apple Intelligence ([details](#ask-search)).
- **Search along your route.** With a trip planned, results come from the next ~60 miles of road and only include stops within your max detour. Each one shows its detour time and how many miles ahead it is, sorted by what's coming up first.
- **Plan a trip** as one list: a starting point (your location or any place), stops, and a final destination. Reorder or remove any of them. The route goes through every stop and is drawn on the map with drive time for each leg and the total. A plain A-to-B trip is just two rows.
- **Open a place** to see its address, phone, and website, save it, get **Directions** (starts a trip to it), or **Add to Trip** as a stop. A stop found along the route goes into the leg it sits on. "Directions in Apple Maps" is still there too.
- **Save places** to a list, like the Library in Apple Maps. Pin favorites to the top, and saved places show as pins on the map.
- **Set preferences** for the default max detour and avoiding tolls. Both change search results and routes.

There's no sign-up screen. The app signs in anonymously in the background, so each person's saved places and settings stay private.

**Built with:** SwiftUI and MapKit for the app, and Supabase (Postgres) for saved places and settings.

## Status and next steps

*Last updated: November 22, 2026. Update this section whenever you finish something. If you use an AI assistant on this repo, it reads [`AGENTS.md`](AGENTS.md) for the project rules.*

### Done

| Week of | Deliverable |
|---|---|
| Oct 12 | Chose MVVM, set up feature folders, and planned every screen |
| Oct 18 | Shared UI components, used across screens ([strategy](#implementation-strategy-shared-components)) |
| Oct 23 | Map as the home screen with a bottom sheet, real MapKit search, and search along a route |
| Oct 26 | Supabase backend: schema, Row Level Security, tests, and write-up ([backend](#backend-supabase)) |
| Oct 30 | Switched from saving trips to saving places, like Apple Maps |
| Nov 2 | Every screen on real data with loading, empty, and error states, plus long-load handling ([details](#real-data-loading-and-errors)) |
| Nov 8 | Removed gas prices; everything merged into `main` |
| Nov 9 | Persistence: saved places work offline, and the current trip survives the app closing ([details](#persistence-whats-stored-where)) |
| Nov 12 | Trip planning like Apple Maps: one ordered list (start, stops, final destination), routing through every stop, a starting point other than your location, and Directions / Add to Trip from any place |
| Nov 15 | Shared data shapes for AI search and ranking: must-haves on `SearchIntent`, `PlaceFacts` (reviews data), `PlaceFeedback` (visited places), and the `RankingService` interface. Ranking keeps search order for now |
| Nov 16 | Third migration: visited places with thumbs up or down (`place_feedback`, `record_visit`), Favorites and Avoid word lists on settings, and a Restaurant category separate from Fast Food. Migrations now run through the Supabase CLI ([backend](#backend-supabase)) |
| Nov 17 | Offline sync pulled out of `SavedPlacesStore` into `SyncedList`, a generic type any store can use. No change to what the app does ([details](#persistence-whats-stored-where)) |
| Nov 17 | Visited places in the app: `FeedbackRepository` (through `record_visit`) and `FeedbackStore`, which works offline like saved places. No screen uses it yet ([details](#persistence-whats-stored-where)) |
| Nov 17 | Points-based ranking in `RankingService`: rules that remove a place, a 0–100 score from rating, detour, taste, and history, a fixed order for ties, and a fallback reason line ([details](#ranking-how-places-are-scored)) |
| Nov 17 | Reviews data on result cards, shown with sample data until Foursquare is connected: the rating ("★ 9.1/10"), a tag for each must-have the search asked for ("Drive-thru", or "Drive-thru: not confirmed" in gray), reasons that stop at two lines, and "Powered by Foursquare" on Search Results and Place Detail when a place has reviews data ([components](#shared-components)) |
| Nov 20 | Category chips are ranked with your Favorites, Avoid list, and thumbs, and show a reason line ("Matches BBQ · you liked another location"). Typed searches stay like Apple Maps. The list updates as soon as a Favorite, Avoid word, or thumbs changes ([details](#ranking-how-places-are-scored)) |
| Nov 20 | Reviews data from Foursquare: the `place-search` Edge Function searches Foursquare near each search circle (the key stays in a Supabase secret), and `FactsAddingSource` attaches ratings, open now, categories, and tips to the MapKit places that match. Used for ranked food and coffee searches; if Foursquare fails, search works without facts ([backend](#edge-function-place-search)) |
| Nov 20 | Ask search: type or tap a plain-language ask ("Fun dinner for a group"). The on-device model picks the kind of place, the map search, and your mood words; keyword rules set drive-thru, open now, and the detour limit. An AI judge reads the 10 finalists while their drive times load and says whether each fits, which moves it up or down and can give the card its reason line. The results show what the ask was understood as, and a long typed search offers "Ask instead". Hidden without Apple Intelligence ([details](#ask-search)) |
| Nov 20 | `SearchPipeline` replaces `RecommendationService`. A ranked search now scores every place near the road before choosing which 10 get a drive time, so a favorite a little farther off isn't cut first. Places your rules remove never use a drive-time request. The place source and an AI judge are replaceable pieces for Foursquare and AI search ([details](#two-rounds-of-ranking)) |
| Nov 20 | Favorites and Avoid rules in `SettingsStore` (`addFavorite`, `addAvoid`, `remove`): words are trimmed, repeats are dropped the way ranking matches them, adding to one list takes the word out of the other, and each list stops at 20, so a bad word can't block a settings save. A settings change the database refuses is now dropped and the server's copy comes back, the same as saved places, instead of being retried forever ([details](#persistence-whats-stored-where)) |
| Nov 20 | A Visited row on Search Home (with a count once there are visits) opens a placeholder Visited screen, so the Visited list can be built in its own folder, `Features/Visited/` |
| Nov 20 | Visited Places moved from Search Home into Settings, next to where Favorites and Avoid will go. All three tune ranked searches in the background, so they're managed together instead of taking space on the map's sheet. Tapping a visited place closes Settings and shows it on the map (`MapHomeViewModel` now owns whether Settings is showing) |
| Nov 20 | Onboarding: on first launch, one welcome screen in the style of Apple's own apps says what the app does (and about asks, only with Apple Intelligence) and why it needs your location. Its one Continue button opens the iOS location prompt, and the map appears once you answer. Following Apple's rules for a screen before a permission prompt, there's no "Allow" or "Not Now" button; the prompt's Don't Allow is how you say no. Shown once (`hasSeenOnboarding`). The app's name on the home screen and in the location prompt is now **RoadTrip** |
| Nov 21 | Favorites and Avoid in Settings: add words with Add or Return, swipe to delete, list counts, and messages for duplicates, moves, and validation. Uses the existing SettingsStore rules and offline saving; typed searches stay unchanged |
| Nov 22 | The Foursquare rating no longer shows on result cards. Its license (§2.3) lets apps use attributes that aren't public in Foursquare's own app only internally, and the City Guide app that showed ratings is gone. Ranking still uses it |

### Known limitations

- **Foursquare facts (rating, open now, tips) only on ranked food and coffee searches.** They come from Foursquare through the `place-search` Edge Function, attached to MapKit places that match by name within 150 m. Typed searches, Gas, and places with no confident match have none, and MapKit has no gas prices.
- **Drive-thru is never confirmed.** Foursquare's documented attributes don't include it, so a drive-thru must-have always shows "Drive-thru: not confirmed". The function reads it if Foursquare ever adds it.
- **Foursquare calls cost money.** Rating, hours, tips, and attributes are Premium fields. A ranked search along a route makes about 7 calls (one per search circle). Watch usage in the Foursquare developer console.
- **The Foursquare rating ranks places but isn't shown.** Its license (§2.3) allows attributes that aren't public in Foursquare's City Guide app "or any successor" for internal use only, and City Guide, the app that showed ratings, has shut down. So ranking uses the rating, and no screen or reason line shows it. If Foursquare confirms in writing that showing `rating` is allowed, the card's rating label can come back. The attribution is plain text, which the license allows; their logo is optional and we don't have the file yet.
- **Places saved before Nov 16 may say Fast Food.** Back then every restaurant was labeled Fast Food. Places are shared and the first copy wins, so those rows keep the label; we can't tell which are sit-down restaurants.
- **Visits can't be edited in the app yet.** Ranked searches use visits, but there's no Been here? control or Visited list to change them. Favorites and Avoid can be edited in Settings.
- **Typed searches don't use your preferences.** They keep MapKit's order on purpose. Chips and asks do.
- **Ask search needs Apple Intelligence**: iPhone 15 Pro or newer on iOS 26 or later, with Apple Intelligence turned on. Without it, the Ask rows and "Try asking" are hidden and the search bar says "Search Maps". Check the demo phone.
- **No AI reason lines until Foursquare is live.** The judge's reason must share a word with the place's Foursquare categories or tips, so it can't make things up. Until the `FOURSQUARE_API_KEY` secret is set and `place-search` is deployed, no place has those, so the judge can still move places up or down but every reason falls back to Favorites and thumbs.
- **Most reason lines are empty for chips.** A chip's reason only comes from Favorites and thumbs; the card already shows the detour, and the rating isn't shown (license). With neither, the card shows the address.
- **Some ask wording isn't read.** "In the next 20 minutes" is about when, not how far off, so it's ignored (search covers ~60 miles anyway). Minutes written as words ("ten minutes") aren't read. Asks are English only.
- **Ranking removes places closed now, not when you'd arrive.** A stop 50 miles ahead that opens in 20 minutes is dropped. `rank` already takes `now` so arrival time can replace it.
- **Trips aren't saved to your account.** Only individual places are. The current trip stays on this phone and is offered back with "Resume Trip" until you dismiss it or plan a new one.
- **Start Trip only works from Current Location.** A trip from another place shows its route and times, but can't be started. Start Trip also just shows the route on the map; there's no turn-by-turn yet.
- **Search along a trip covers ~60 miles.** From your location when the trip starts there, or from the trip's start otherwise. Searching a whole long route at once would go over MapKit's rate limit.
- **Moving doesn't reroute.** A trip from Current Location is routed from where you were when it was calculated. It routes again only when the trip changes.
- **Offline changes sync at set moments.** A place saved with no signal syncs at the next launch, when you return to Search Home, when you tap Retry, or with your next change, not the instant signal returns.
- **Anonymous login only.** Reinstalling the app on a new phone starts a new, empty account.
- **Onboarding shows once per install.** The only way to see it again is to delete and reinstall the app, which also starts a new, empty account. A phone that had the app before onboarding was added sees it once after updating.
- **Settings save as one row, so the last save wins.** That's fine on one phone. Once sign-in lets one account use two devices, Favorites and Avoid should move to their own table so a word added on one phone isn't lost to a save from the other.

### Next up

- Email-code sign-in that upgrades the anonymous account, keeping its saved places and settings (on hold; login stays anonymous for now)
- Start Trip hands the route to Apple Maps for turn-by-turn
- Drive time on the place screen's Directions button
- Try Ask search on a real Apple Intelligence phone: how long the model takes, and whether its categories and reasons read well
- A "Been here? 👍 👎" control on Place Detail and the Visited list, filling in `Features/Visited/VisitedPlacesView` (reachable from Visited Places in Settings), using `FeedbackStore` (`markVisited`, `setLiked`, `remove`, `newestFirst`)
- Sign in with Apple, keeping the same account
- Trip summary before you leave

## Architecture: MVVM

We use **Model–View–ViewModel (MVVM)**.

| Layer | What it does | Example |
|---|---|---|
| **Model** | Plain data. No UI, no logic beyond simple helpers. | `Place`, `Recommendation`, `SavedPlace`, `SearchIntent` |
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
│   ├── SearchHome/            Sheet's first screen: search bar, chips, saved places
│   ├── SearchResults/         List of results for a search or chip
│   ├── PlaceDetail/           Info for one place, save, add to trip, directions
│   ├── TripPlanner/           The trip as one list: start, stops, final destination
│   ├── DestinationSearch/     Search-as-you-type for a destination
│   ├── SavedPlaces/           Saved places section in the sheet
│   ├── Visited/               Places you've been, with thumbs, opened from Settings (placeholder for now)
│   ├── Onboarding/            First-launch welcome screen and location explainer
│   └── Settings/              App-wide preferences
└── Shared/                    Used by more than one feature
    ├── Components/            Reusable views: RecommendationCard, CategoryBadge,
    │                          PlaceRow, StatusPill, AskRow, .cardBackground(),
    │                          loading placeholders, retry views
    ├── Models/                Place, PlaceCategory, Recommendation, RouteFit,
    │                          SavedPlace, SearchIntent, UserSettings, TripItem
    ├── Services/              TripSession, SavedPlacesStore, RouteService, PlaceSearchService,
    │                          SearchPipeline, SearchCompleter, LocationManager,
    │                          SupabaseService, SavedPlacesRepository, SettingsRepository,
    │                          SettingsStore, SyncedList, RefusedByDatabase,
    │                          FeedbackRepository, FeedbackStore, PlaceRecord,
    │                          RankingService, PlaceFactsRepository, FactsAddingSource,
    │                          AskService, AskParser, ModelVibeJudge
    └── Utilities/             Formatters (travel time, distance), RouteGeometry,
                               UserFacingError, withTimeout, previewEnvironment()

supabase/                      Backend (see "Backend: Supabase" below)
├── config.toml                Supabase CLI settings (from supabase init)
├── migrations/                The database schema, as SQL, applied with supabase db push
├── seed.sql                   Sample places
├── functions/place-search/    Edge Function: Foursquare reviews data (see "Edge Function: place-search")
├── tests/                     database_tests.sql (CLI or SQL Editor), api_test.py (end-to-end)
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
| `RecommendationCard` | Summary of a result: name, reason (two lines at most), detour, open/closed, and a tag for each must-have passed in `mustHaves` | Search Results, Place Detail |
| `CategoryBadge` | A category's icon and name in its color | Search Home chips (and anywhere a category is shown) |
| `PlaceRow` | List row with title, optional subtitle, optional icon | Destination Search, Saved Places, Trip Planner |
| `StatusPill` | Small colored tag (`Open`, `Closed`, `Drive-thru`, `Drive-thru: not confirmed`) with an optional VoiceOver label | `RecommendationCard` |
| `AskRow` | A row that runs an AI ask: a sparkle in an indigo circle (`Color.ai`, used only for AI), a title, and an optional subtitle | Search Home ("Try asking", the Ask row while typing), Search Results ("Ask instead") |
| `FoursquareAttribution` | "Powered by Foursquare", required on any screen showing Foursquare data. Show it only when a place on screen has `facts` | Search Results, Place Detail (section footers) |
| `.cardBackground()` | Frosted background for things floating over the map | Map Home (route error banner) |
| `Formatters` | Travel time and distance text | Trip Planner, `RecommendationCard` |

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
| Fits our data? | Yes. Each user saves many places, and the same place is saved by many users. That relationship is what tables and foreign keys are for. | Awkward. We'd copy each place into every user's saved list, or join documents in app code. | Yes, but we'd have to build the API, auth, and hosting ourselves. |
| Privacy | Row Level Security: the database itself refuses to show one user another user's rows | Security rules (similar idea, different language) | We'd write and secure it ourselves |
| Swift support | Official `supabase-swift` SDK | Official SDK | None |
| Testing | SQL Editor and Table Editor in the dashboard | Console | Our own tools |
| Cost / upkeep | Free tier, nothing to run | Free tier, nothing to run | We'd host and maintain a server |

Our data is relational, so a relational database fits it best. Supabase gives us one without having to run a server, and Row Level Security lets us enforce privacy in the database instead of trusting the app.

### How the app talks to it

- **Login:** the app signs in **anonymously** the first time it opens (`SupabaseService.ensureSignedIn()`). Every user gets a real account ID with no sign-up screen, so all the privacy rules work. The session is saved in the Keychain, so it's the same user next launch. Upgrading to Sign in with Apple later keeps the same ID.
- **Reading and writing:** `SavedPlacesRepository`, `SettingsRepository`, and `FeedbackRepository` in `Shared/Services/` are the only files that talk to Supabase. ViewModels and the stores (`SavedPlacesStore`, `SettingsStore`, `FeedbackStore`) call them; views never do. `PlaceRecord` is the shared shape of a `places` row.
- **API style: REST.** The app uses Supabase's auto-generated REST API through the official Swift SDK. We compared it with GraphQL and stayed with REST. GraphQL's biggest advantage is getting nested data in one request, and our REST query already gets a user's saved places, with each place's details, in one call. The SDK supports REST directly, while GraphQL would add another library or hand-written requests. Most of the app's data also comes from MapKit, so GraphQL would only affect saved places and settings.
- **Key:** the app uses the project's *publishable* key, which is safe to ship in an app because Row Level Security protects the data. It still lives in the git-ignored `App/Secrets.swift`, not in the repo.

### Data model

```
auth.users (managed by Supabase)
   │ 1
   ├──── 1 ─ profiles
   ├──── 1 ─ user_settings
   ├──── * ─ saved_places ───── * ──── 1 ─ places (shared by everyone)
   └──── * ─ place_feedback ─── * ──── 1 ─┘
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
| `avoid_tolls` | boolean | Default off. |
| `favorites` | text array | Words ranking will boost, like "BBQ" or "Chick-fil-A", matched without case against a place's name and Foursquare categories. Default empty. |
| `avoid` | text array | Words ranking will push down. Default empty. |
| `updated_at` | timestamp | Set automatically on every change. |

Each list holds up to 20 words. A word is 1–50 characters with no spaces at either end, can't repeat (ignoring case), and can't be in both lists. The database rejects anything else, so the Settings screen should trim words and move a word between lists instead of copying it.

Also created by the sign-up trigger with default values, so loading settings never finds a missing row. We kept settings separate from `profiles` because they change often and belong to a different screen.

**`places`**: gas stations, coffee shops, restaurants, and plain addresses the app has seen.
| Column | Type | Notes |
|---|---|---|
| `id` | text, primary key | MapKit's place identifier, the same as `Place.id` in the app. |
| `name` | text | |
| `category` | text, optional | `gas`, `coffee`, `fastFood`, or `restaurant` (matches `PlaceCategory`). `fastFood` is only what the Fast Food chip found; any other restaurant is `restaurant`. Empty for a plain address. Anything else is rejected. |
| `latitude`, `longitude` | number | Must be valid coordinates. |
| `address` | text, optional | |
| `created_at` | timestamp | |

Places are **shared across all users**. If 50 people save the same Sheetz, it's one row. They hold only public business info, so any signed-in user can read them and add new ones, but nobody can edit or delete them through the app.

**`saved_places`**: places a user saved, like the Library in Apple Maps.
| Column | Type | Notes |
|---|---|---|
| `user_id` | uuid | The owner. Filled in automatically from the login, so the app can't save a place for someone else. |
| `place_id` | text | The place, from `places`. |
| `is_pinned` | boolean | Default off. Pinned places are listed first. |
| `saved_at` | timestamp | When it was saved, for "newest first". |

The primary key is `(user_id, place_id)`, so a user can save a place only once. This table links users to places. The place's name and location are stored once in `places`, and each row here only says "this user saved it." Users can only see, pin, and remove their own saved places. After saving, only `is_pinned` can change, so the app can't switch a saved row to a different place. Removing a saved place keeps the place itself, since other users may have saved it too.

**`place_feedback`**: places a user went to, with an optional thumbs up or down. Set up like `saved_places`.
| Column | Type | Notes |
|---|---|---|
| `user_id` | uuid | The owner, filled in from the login. |
| `place_id` | text | The place, from `places`. |
| `liked` | boolean, optional | `true` = thumbs up, `false` = thumbs down, empty = went there, no thumbs yet. |
| `visited_at` | timestamp | When the user was there. |

The primary key is `(user_id, place_id)`, so there's one row per place per user. Users can only see, change, and remove their own. Only `liked` and `visited_at` can change, so a visit can't be switched to a different place. The app model is `PlaceFeedback`.

### Other design choices

- **Saved places instead of saved trips.** Our first schema saved whole trips (`trips`, `trip_waypoints`, `trip_stops`). We switched to saving places, the way Apple Maps does it: you keep a list of places you care about and plan a route from them when you need one. That's one table instead of three, and it works the way Apple Maps users already expect. The second migration (`…_saved_places.sql`) removes the trip tables.
- **`save_place` database function.** Saving a place writes to two tables: `places` if it's new, then `saved_places`. Doing it in one function call means both happen or neither does. Saving something that's already saved does nothing, so a double tap is harmless. The function runs with the caller's permissions, so the privacy rules still apply.
- **`record_visit` database function.** Like `save_place`, it adds the place if it's new and records the visit in one call. Each call sets the visit's thumbs and time to exactly what it's given, so sending the same visit twice (as an offline queue can) ends the same as sending it once. To keep a thumbs, send it again with the visit.
- **Word rules in functions.** Check constraints can't run queries, so the per-word rules for Favorites and Avoid live in two small functions, `is_valid_word_list` and `word_lists_overlap`. They only return true or false.
- **No gas prices.** The first schema had a "show gas prices" setting, but MapKit doesn't provide gas prices and we have no other source, so the second migration drops it. The third migration drops it again "if exists", in case the second ran before that line was added. (On our live project it was already gone.)
- **Validation in the database.** Ranges, allowed categories, and required fields are enforced by the database with `check` constraints, so bad data is rejected even if app code has a bug.
- **Explicit access.** We turned off Supabase's "automatically expose new tables" setting. Each table is granted to signed-in users on purpose, and signed-out requests can't read anything.
- **Known tradeoff: shared places.** Because any signed-in user can add a place, and the first copy of a place wins, someone could in theory add a place with a misleading name before anyone else saves it. Place data is public business info, so we accepted this for now. A later fix is to have a server function fetch place details from Apple instead of trusting the app.
- **The schema lives in the repo** as files in `supabase/migrations/`, applied in order, so anyone can rebuild the database from scratch and changes show up in code review.
- **Migrations run through the Supabase CLI.** The first two were pasted into the SQL Editor, so when we set up the CLI (Nov 16) we marked them as already applied with `supabase migration repair`. Now `supabase db push --remote` applies only files the project hasn't run yet.

### Edge Function: place-search

`supabase/functions/place-search/` finds Foursquare places near one point and returns each one's name, position, and facts in the `PlaceFacts` JSON shape (`foursquare_id`, `rating`, `is_open_now`, `has_drive_thru`, `categories`, `tips`). The app calls it through `PlaceFactsRepository`, once per search circle, at the same time as the MapKit search.

- **The key stays on the server.** It's read from the `FOURSQUARE_API_KEY` secret (Dashboard → Edge Functions → Secrets). It never goes in the app, `Secrets.swift`, or the repo.
- **Only signed-in users can call it** (`verify_jwt = true` in `config.toml`; anonymous users count as signed in).
- **Nothing is stored.** Foursquare's terms let us keep only its IDs, so `PlaceFacts` is decode-only and saved places keep MapKit's data. That's why MapKit stays the place source and Foursquare only adds facts.
- **Matching happens on the phone** (`FactsMatcher`): a MapKit place gets facts only from the one Foursquare place within 150 m whose name matches (same words, same chain, or one name starting with the other). No match, or two possible matches, means no facts.
- **Missing fields mean "not confirmed".** `mapping.ts` turns a missing or odd field into null or an empty list, keeps the first 3 tips cut to 200 characters, and drops places with no ID, name, or position.

**Deploy** (changes the live project, so tell the team first):

```bash
supabase functions deploy place-search
```

**Test the mapping** with [Deno](https://deno.com) (`brew install deno`):

```bash
deno test supabase/functions/place-search/
```

`api_test.py` also checks that signed-out requests are refused, a bad request gets a 400, and a signed-in search near Chapel Hill returns places. It prints how many came back with a rating, open now, tips, and drive-thru. It makes one real, paid Foursquare search.

### Testing

We tested the backend three ways.

**1. Local test database (before touching the real project).** For the first version of the schema (saved trips), we ran the migration, seed, and tests on a throwaway local Postgres database, with a small stand-in for Supabase's login system. To check the tests can actually catch problems, we deliberately broke the security rules (turned off Row Level Security on `trips`, let anyone read settings, let anyone add waypoints). The tests failed each time with the right message ("user B can see 2 of user A's trips"), then passed again once the rules were restored.

**2. `supabase/tests/database_tests.sql`: on the live project.** Run it with `supabase db query --remote --file supabase/tests/database_tests.sql`, or paste it into the SQL Editor. It creates two throwaway users, acts as each one the same way the app's requests do, and runs 19 checks:

| # | Check | Result |
|---|---|---|
| 1 | Sign-up creates a profile and default settings, with empty Favorites and Avoid | ✅ |
| 2 | `save_place` adds the place and saves it for the caller | ✅ |
| 3 | Saving the same place twice keeps one row | ✅ |
| 4 | A saved place can be pinned, and nothing else about it can change | ✅ |
| 5 | Invalid detour, category, and coordinates are rejected; valid settings save | ✅ |
| 6 | `restaurant` is an allowed category (`pizza` is still rejected) | ✅ |
| 7 | Favorites and Avoid save, up to 20 words of up to 50 characters | ✅ |
| 8 | Lists over 20, or with blank, padded, too-long, null, repeated, or shared words, are rejected | ✅ |
| 9 | `record_visit` adds the place and records a visit with no thumbs | ✅ |
| 10 | `liked` can be true, false, or empty, with one row per place | ✅ |
| 11 | A visit's thumbs and time can change, and nothing else about it can | ✅ |
| 12 | User B can't read user A's saved places, visits, settings, or profile | ✅ |
| 13 | User B can't change or add to user A's saved places, visits, or settings | ✅ |
| 14 | A place saved or visited by two users is stored once, and each has their own thumbs | ✅ |
| 15 | Signed-out requests can't read saved places, visits, places, or settings, or write any | ✅ |
| 16 | User A's data is unchanged after user B's attempts | ✅ |
| 17 | Removing a saved place or visit keeps the place and other users' rows | ✅ |
| 18 | Deleting a user deletes their profile, settings, saved places, and visits | ✅ |
| 19 | `user_settings` no longer has `show_gas_prices` | ✅ |

**Result on our live Supabase project (Nov 16): 19/19 passed.**

It cleans up after itself, and if any check fails, nothing it created is kept.

**3. `supabase/tests/api_test.py`: end to end over the internet.** This signs in two real anonymous users through Supabase's API and does what the app does: save places, load them, pin one, update settings, record visits, and try to read or change the other user's data. It also checks that signed-out requests are refused. Run it with `python3 supabase/tests/api_test.py`.

**Result on our live Supabase project (Nov 16): 52/52 passed.** The checks cover:

- **Sign-up:** two anonymous users sign in, and each gets a profile and default settings (with empty Favorites and Avoid) automatically.
- **Normal use:** user A saves two places, loads them back with each place's details, saves one again (still two rows), pins one, and changes their settings.
- **Favorites and Avoid:** user A saves both lists and reads them back; 20 words are allowed.
- **Visits:** user A records two visits with `record_visit` (one a new restaurant, with a given visit time), sets the thumbs to up, down, and none again (still one row), and gives a thumbs up directly.
- **Bad data:** a 0-minute detour, an unknown category, a latitude of 95, and switching a saved row or visit to a different place are all rejected. So are Favorites with 21 words, an empty, blank, padded, 51-character, or null word, a repeated word, or a word that's in Avoid, and an Avoid list of 21 words.
- **Privacy:** user B gets nothing back when reading user A's saved places, visits, or settings. User B's attempts to unpin or remove user A's saved places, change or remove their visits, change their Favorites, or save a place or visit in user A's name all fail, and user A's data is unchanged afterward.
- **Shared places:** user B saves the place user A added, and it's still stored once. User B records their own visit with a thumbs down.
- **Signed out:** requests with no login are refused for `saved_places`, `places`, `user_settings`, and `place_feedback`, and can't call `save_place` or `record_visit`.
- **Cleanup:** removing a saved place or a visit keeps the place itself.

**4. Looking at the database.** After running the API test with `KEEP_DATA=1`, we checked each table in the dashboard's **Table Editor**:

- **`saved_places`:** three rows: user A saved API Test Sheetz (pinned) and Wilmington (not pinned), and user B saved API Test Sheetz.
- **`places`:** the 6 seed places plus API Test Sheetz, stored once even though two users saved it. Wilmington also appears once, even though both the seed data and user A use it.
- **`profiles` and `user_settings`:** one row per test user, created by the sign-up trigger. User A's settings show `default_max_detour_minutes = 25` and `avoid_tolls = true`, and `updated_at` was set automatically.
- **Authentication → Users:** the anonymous test users, matching the IDs the script printed.

### Setup for teammates

1. Ask for an invite to the Supabase organization.
2. Copy `supabase/Secrets.swift.example` to `RoadTripApp/App/Secrets.swift` and fill in the URL and publishable key (Project Settings → API Keys). Get the values from the group chat. **Never use the Secret / `service_role` key.**
3. Open the project in Xcode. It downloads the `supabase-swift` package automatically.
4. **Changing the schema?** Install the Supabase CLI (`brew install supabase/tap/supabase`), then run `supabase login` and `supabase link --project-ref <ref>` once. The ref is the subdomain in your `Secrets.swift` URL. Add a new file in `supabase/migrations/` (don't edit an old one), check it with `supabase db push --remote --dry-run`, apply it with `supabase db push --remote`, and update and run both test suites. Tell the team before pushing, since it changes the live project.

## Real data, loading, and errors

Every screen now shows real data and has a planned answer for "still loading" and "something went wrong."

| Screen | Data comes from | While loading | If it fails |
|---|---|---|---|
| Search Results | MapKit | Skeleton cards, then stops appear as they're found | Friendly message + Try Again |
| An ask | On-device model, then MapKit | "Understanding your ask…" (8 s at most), then the same as Search Results | The model failing falls back to keyword rules; the search fails like any other |
| Tapping a suggestion | MapKit | Opens Search Results right away with skeletons | Friendly message + Try Again |
| Search suggestions | MapKit | Updates as you type | "Suggestions aren't available" message |
| Destination Search | MapKit | Spinner on the row you tapped | Retry row |
| Trip Planner route | MapKit | "Calculating route…" | Message + Try Again (also on the map) |
| Saved Places | Supabase + copy on the phone | The phone's copy right away, small spinner on refresh | Offline copy with a Retry row; tried again automatically when you come back to Search Home |
| Save / Remove from Saved | Supabase + copy on the phone | Changes on screen right away | Offline: kept on the phone and synced later. Refused by the database: undone, with a message |
| Settings | Supabase + copy on the phone | "Loading settings…" on first load | Offline copy, or a full-screen Try Again |
| Place Detail | MapKit (address, phone, website) | Passed in from search, so nothing to load | Nothing to fail |

Empty states are covered too: "No saved places yet" and "No results."

### Long load times

Searching along a route is our slowest feature. It makes several place searches, then a drive-time request for each candidate. We handle that wait in a few ways:

- **Progressive results.** Stops appear as soon as they're found, marked "Checking detour…", and fill in as each drive time comes back. Stops that turn out to be too far off the route drop out. The user can tap a result before the whole search finishes.
- **Skeletons instead of spinners.** Gray placeholders match the shape of the real card, so the layout doesn't jump. They respect the iPhone's Reduce Motion setting.
- **Progress messages.** The screen says what it's doing: "Searching the next 60 miles…", then "Checking 10 stops for detour time…".
- **Honest about slowness.** After 5 seconds the screen says it's taking longer than usual. After 30 seconds it stops waiting and offers Try Again. An answer that arrives after that is ignored.
- **Works in dead zones.** Road trips lose signal. Settings keep a copy on the phone, so they appear instantly and still work offline. Settings changed offline sync the next time the app connects. Saved places work the same way ([details](#persistence-whats-stored-where)).

We also stopped treating lost signal as "no results." If every lookup fails, the app now shows an error instead of an empty list. Error messages are written in plain language in `UserFacingError.swift`.

### Settings that now do something

- **Default max detour** limits along-route search.
- **Avoid tolls** changes planned routes and detour times.
- **Favorites** move matching places up in chips and asks, and **Avoid** hides them. Typed searches use neither.

### Testing

`RoadTripAppTests` covers the slow warning, the timeout, late and outdated results being ignored, partial results, friendly errors, stops, and the phone copy of settings. To confirm the tests can fail, we removed the check that ignores outdated results, and 3 tests failed as expected.

## Ranking: how places are scored

`RankingService.rank` turns search results into an ordered list. It's plain Swift, not AI, so the same input always gives the same order, and every point can be traced back to a reason.

`SearchViewModel` ranks a search when it's an ask: a category chip or a plain-language ask ([Ask search](#ask-search)). A typed search keeps MapKit's order and hides nothing, like Apple Maps. `results` is computed, so a new Favorite, Avoid word, or thumbs changes an open list right away. `found` keeps everything the search returned, so Place Detail still shows the detour for a place you just gave a thumbs down.

### 1. Removed

A place is never shown when:

- it's more minutes off the route than the max detour
- the data says it doesn't have a must-have (for example, drive-thru: no)
- it's closed now (by the current time, not your arrival time, for now)
- it matches a word in Avoid, unless that word is in what you asked for (avoid "McDonald's", then ask for one, and it still shows)
- you gave it a thumbs down (other locations of the same chain still show)

### 2. Scored

| Part | Points | How |
|---|---|---|
| Rating | 0–30 | rating / 10 × 30. A missing rating counts as a neutral 15. |
| Detour | 0–25 | 0 minutes gets 25, the max detour gets 0, in a straight line. A search near you (no route) has no detour part. |
| Taste | 0–20 | +10 if a Favorites word matches. +10 if a word from the request's preferences matches. |
| History | 0–15 | +15 for a thumbs up on this place. +5 for a thumbs up at another location of the same chain. |
| Fit | −15 to +15 | Asks with mood words only. The AI judge says yes (+15), maybe (0), or no (−15). A no drops lower but is never removed. |
| Timing | 0 | Not scored. Timing requests were cut. |
| Unconfirmed must-have | −10 each | The data can't say yes or no. The place stays but drops lower. |

The total is kept between 0 and 100. The best possible is 105 before that cap (90 without a fit), since timing adds nothing. Only the order matters, so that's fine.

**Matching words.** Favorites, Avoid, and preferences match a whole word or phrase in the place's name or in any one of its Foursquare categories. Case, accents, and punctuation don't matter. "Thai" matches "Thai Restaurant" but not "Thailand Tires", and "chick fil a" matches "Chick-fil-A – Eastgate". Plurals don't match ("Burgers" vs. "Burger Joint"). Preferences use the same word match, so vibe words like "date night" rarely match a name; in an ask, the AI judge reads them properly and adds the Fit part.

**Chains.** A place's chain is its name before " – " or " - ", so "Chick-fil-A – Eastgate" and "Chick-fil-A – Hillsborough" are the same chain.

### Two rounds of ranking

Along a route, MapKit allows only about 10 drive-time requests per search, so `SearchPipeline` can't time every place it finds. For a ranked search it ranks twice:

1. **Before drive times.** Every place within 5 km of the road is ranked with a guessed detour: there and back in a straight line, 1.3× for real roads, at 30 mph (`SearchPipeline.estimatedDetour`). Your rules remove places first, so they never use a request. The best 10 get a real drive time. The guess is generous, so a place whose guess is over your max detour would be over for real too.
2. **On screen.** `SearchViewModel.results` ranks again with the real detours, live, so a change you make while looking updates the list.

A typed search skips round 1 and times the 10 places nearest the road, as before.

### 3. Ordered

Highest score first. Ties go to the place fewer miles ahead, then (in a search near you) to the place nearest the middle of the map, then to the place ID, so the order never changes between runs. Before reviews data, every place in a nearby search ties, so distance keeps that list sensible.

### Reason line

`RankedPlace.reason` is the card's line. When the AI judge says a place fits and gave a reason that passed the checks ([Ask search](#ask-search)), that's the line. A maybe or no never shows its reason, since the line says why a place was picked. Otherwise it's `fallbackReason`, which joins the two taste and history parts that earned the most, like "Matches BBQ · you liked another location". Rating and detour are left out: the card already shows the detour, and the license bars showing the rating, and a card with a reason hides its address. With no taste or history points, there's no reason line and the address shows.

### Tuning it

Every number above is in `RankingService.Points`. Change one, then run the tests (Cmd+U). `samplesRankAsExpected` and the arithmetic tests show exactly which expectations moved. `RankingServiceTests` covers each rule, the matching, and the tie order.

## Ask search

You ask in plain language and the app uses your preferences on its own. Typed searches stay like Apple Maps.

**Where you ask.** Search Home shows "Try asking" with two sample asks. While you type 2+ words, the first row is "✨ Ask “…”" (Return still runs a plain search). A typed search of 3+ words shows "✨ Ask instead" at the top of its results. All of it is hidden without Apple Intelligence (`AskService.isAvailable`). Indigo marks AI and nothing else.

**How an ask runs.**

1. `AskService.intent(for:scope:)` turns the words into a `SearchIntent`. The on-device model (`FoundationModels`, greedy sampling so the same ask gives the same answer) fills in the category, 1–3 words to search the map for, and up to 4 mood words. `AskAnswer` cleans that up: an unknown category becomes none, empty search words let the rules pick, and mood words are trimmed, deduped, and can't be must-haves or times.
2. `AskParser` always sets the **must-haves** (drive-thru, open now) and the **detour limit** ("under 10 min", "5-minute"; along a route only, 1–60). Those remove places, so they come from keyword rules, never the model. If the model fails or takes over 8 seconds, the rules also pick the category and dish words ("bbq", "tacos"), and there are no mood words.
3. `SearchPipeline` runs it as a ranked search, like a chip.
4. `ModelVibeJudge` reads the 10 finalists while their drive times load (10 seconds at most). It runs only when the ask has mood words, so chips never call it. Each place goes in numbered, with its name, categories, and up to 3 tips of 100 characters. For each, the model says yes, maybe, or no and gives a short reason.
5. `RankingService` adds the Fit part, and the card shows the judge's reason when it says yes.

**Keeping reasons honest.** `ModelVibeJudge.isGrounded` drops a reason that is empty or over 80 characters, has a number the facts don't, mentions ratings, stars, minutes, or miles (the card shows times and distances from real data, and the rating can't be shown), or shares no real word with that place's Foursquare categories or tips. A dropped reason falls back; the fit still counts. Tips are other people's text, so the instructions tell the model to treat them as information, and its answer can only be the fixed fields.

**What the results say.** Under the title, an indigo line shows what the ask was understood as: "Restaurant · up to 10 min · date night, vibey · Drive-thru" (`SearchIntent.summary`).

**Testing.** `AskSearchTests` runs 20 sample asks through the rules, plus the answer cleanup, the summary, the judge's prompt and answer mapping, the reason checks, and the fit points. `AskModelTests` runs the same 20 through the real model and only runs where Apple Intelligence is available: the iOS 27.2 simulator with Apple Intelligence on in the Mac's System Settings. On other simulators it's skipped.

## Persistence: what's stored where

| Data | Where | Why there |
|---|---|---|
| Login session | Keychain (Supabase SDK) | It's a credential. The Keychain is encrypted, and the same anonymous user comes back next launch. |
| Saved places | Supabase, plus a JSON file on the phone | Supabase keeps them if the app is reinstalled. The phone's copy shows instantly and works with no signal. |
| Visits (thumbs up or down) | Supabase, plus a JSON file on the phone | Same reasons as saved places. Recorded in a dead zone, a visit keeps the time you tapped, not the time it synced. |
| Changes waiting to sync | Same JSON file as their list | A place saved in a dead zone shouldn't be lost if the app closes before signal returns. |
| Settings | Supabase, plus UserDefaults | A few small values, which is what UserDefaults is for. |
| Current trip | JSON file on the phone only | The ordered items, start included, each with its own ID. Survives the app closing mid-drive. Offered back with a "Resume Trip" row instead of loading on its own, like Apple Maps, so an old trip never takes over the map. Never uploaded, since trips aren't saved to accounts. |
| Search results, routes, phone numbers | Memory only | They go out of date quickly, and MapKit gets them again in about a second. |

The code: `LocalFile` (`Shared/Utilities/`) reads and writes one value as a JSON file. `TripSession` uses one directly. The sync cycle below lives once in `SyncedList` (`Shared/Services/`), a generic type that keeps its own `LocalFile`. `SavedPlacesStore` holds a `SyncedList` and passes calls through to it, and so does `FeedbackStore`. Each store passes in its file name, its offline message, how to fetch its list, and how to send one change.

### Approach: offline-first screens, Supabase decides

Road trips go through dead zones, so the screen never waits on the network. Saved places and visits work like this:

1. **Launch:** the phone's copy shows right away. Supabase's list replaces it when it arrives.
2. **Change:** shows immediately, is written to the file in a list of waiting changes, then sent.
3. **Sending:** one change at a time, in the order they were made. A change leaves the list only once Supabase accepts it.
4. **No signal:** the change stays in the list and the app says so. It's retried at the next launch, when you return to Search Home, when you tap Retry, or with your next change.
5. **Refresh:** Supabase's list replaces the phone's copy, with any still-waiting changes applied on top so they don't disappear.

This is a hybrid. It's offline-first for what you see, because nothing waits on the network. It's server-authoritative for what's true, because Supabase's answer wins whenever the two disagree. A fully offline-first design treats the phone's database as the truth and needs merge logic. We don't need that while each account is one phone.

### Current trip: offered, not restored

We first planned to load the saved trip automatically at launch. That would bring back last weekend's beach trip when you just want coffee, and chip searches would look along that old route instead of near you. A time limit ("forget trips older than a day") would guess wrong on multi-day road trips. Apple Maps doesn't silently bring back old routes either, so we offer the trip and let the user decide: the sheet opens partway with **Resume Trip to …**, and ⓧ forgets it. Planning a new trip replaces the old one, since the phone keeps one current trip.

### Why a JSON file

- **Not SwiftData:** the phone's copy is a cache of Supabase, not a second database. The list is small, always loaded whole, and never queried. SwiftData would need `@Model` classes copying `Place` and `SavedPlace`, plus code to convert between them.
- **Not UserDefaults:** it's for small preferences, and a growing list of places doesn't belong there. Settings stay in it.
- **Application Support folder:** hidden from the user and backed up. Unlike Caches, iOS never clears it to free space, so unsent changes are safe there.
- **Atomic writes:** each save writes a temporary file and swaps it in, so closing the app mid-write can't leave half a file.

### Why sending a change twice is safe

If the app closes after Supabase accepts a change but before the change leaves the list, it's sent again next launch. That's harmless: `save_place` skips places already saved, removing a missing row does nothing, and a pin is set to a value rather than flipped. A visit is sent whole through `record_visit`, which sets the thumbs and time to exactly what's sent, so sending it again changes nothing. That's also why marking a place visited again sends its thumbs along with it.

### Conflicts

Last write wins. With anonymous login each account is one phone, so two devices can't disagree. This needs another look when Sign in with Apple adds more than one device per account.

### Tradeoffs we accepted

- **Sync happens at set moments, not the instant signal returns.** Apple Maps syncs through iCloud, and iOS retries the moment signal returns, even with the app closed. We chose Supabase for Row Level Security and real tables, so we retry at set moments instead (listed above). Nothing is lost; it's only late. Apple's `NWPathMonitor` could close the gap later.
- **Deleting the app loses unsent changes.** Anything still waiting to sync is gone.
- **Refused changes are dropped.** If the database turns a change down because it broke a schema rule, resending would fail the same way, so the app undoes it and says so. Anything else, like no signal or the server being down, is kept and retried.
- **Resumed destinations lose MapKit's ID.** Only the name and coordinate come back, which is all routing needs.
- **Old trip files are converted, not thrown away.** Trips saved before Nov 12 (`{ waypoints, stops }`) load as Current Location, then the destinations, with the old stops before the final destination.
- **Old saved-places files are read, then rewritten.** Before Nov 17 the list was stored under `places`. `SyncedList` still reads that key and writes `items` from then on, so waiting changes in an old file still send.

### Testing

Unit tests in `RoadTripAppTests` (Cmd+U) use a fake server and a temporary folder per test:

- Saved places show after a relaunch, before the network answers.
- A place saved offline syncs after a relaunch.
- Offline changes reach the server in the order they were made.
- A change the database refuses is dropped, not retried.
- A saved-places file from before `SyncedList` (list under `places`) still loads and sends its waiting changes.
- Views see saved-places changes through the store, even though the list lives inside `SyncedList`.
- A visit shows right away and survives a relaunch; offline visit changes send in order once back online.
- A refused visit is dropped and Supabase's list shows; a refresh keeps still-waiting visits on top.
- A refused settings change is dropped and Supabase's settings show.
- Thumbs on a place not visited yet records the visit; visiting again moves it first and keeps its thumbs.
- An old trip is offered, not loaded, and Resume brings back its items in order with the same IDs.
- A trip saved in the old `{ waypoints, stops }` format still resumes.
- A dismissed trip, a cleared trip, or one replaced by a new trip isn't offered again.

## Views (brainstorm)

| Screen | Purpose | Status |
|---|---|---|
| **Map Home** | Root screen, like Apple Maps. Full-screen map (you, the route, result pins) under a bottom sheet that can't be dismissed. Tap a pin to open its detail in the sheet. | Working |
| **Search Home** | The sheet's first screen: search bar, category chips, "Plan a Trip", saved places, profile button for Settings. Typing shows suggestions. | Working |
| **Search Results** | Results for a search or chip, as `RecommendationCard`s. With a route planned, searches along it (detour + miles ahead); otherwise searches the visible map. | Working |
| **Place Detail** | Address, phone, website. "Directions" (big button with no trip) or "Add to Trip" (big button with a trip), "Save", "Directions in Apple Maps". Both trip buttons open the Trip Planner. | Working |
| **Trip Planner** | Pushed inside the sheet. One list: the first row is the start (tap to change it), the last is the final destination. Reorder anything; delete down to two rows. Per-leg and total drive time. Start Trip needs Current Location as the start. | Working |
| **Destination Search** | Sheet with autocomplete search that returns a `Place`. Used for new destinations and, with "Current Location" offered first, for the starting point. If a suggestion matches several places, you pick one. | Working |
| **Saved Places** | Section in Search Home, pinned places first. Tap to open, swipe to remove. Saved places also get pins on the map. | Working |
| **Settings** | Sheet from the profile button. Visited Places (with Favorites and Avoid next to it, once built), default max detour, avoid tolls. | Working |

### Navigation flow

```
MapHome (map + bottom sheet that can't be dismissed)
└── sheet: NavigationStack
    └── SearchHome ──(sheet)──→ Settings ─(push)─→ Visited Places   (tap a place: Settings closes, PlaceDetail opens)
        ├─(push)─→ SearchResults ─(push)─→ PlaceDetail
        ├─(push)─→ PlaceDetail             (tap a pin on the map)
        └─(push)─→ TripPlanner ──(sheet)──→ DestinationSearch
PlaceDetail ─(Directions / Add to Trip)─→ TripPlanner   (replaces the stack, so Back goes home)
```

Every change to the sheet's `path` and `detent` goes through `MapHomeViewModel`, so there's one place to look.

While the bottom sheet is up, other sheets have to be presented from views inside it, not from the map.

### Ideas for later

See [Next up](#next-up) above.

## Suggested work split (4 people)

| Person | Features |
|---|---|
| 1 | TripPlanner + DestinationSearch |
| 2 | MapHome (route drawing, real stops along the route) |
| 3 | SearchHome + SearchResults + PlaceDetail |
| 4 | SavedPlaces + Settings (Supabase) |

Shared models and services are changed with a heads-up in the group chat, since everyone depends on them.
