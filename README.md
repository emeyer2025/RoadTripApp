# RoadTripApp

An iOS app (SwiftUI + MapKit) for finding food, gas, and other stops along the way to your destination. Built by App Team Carolina.

## Architecture: MVVM

We use **Model–View–ViewModel (MVVM)**.

| Layer | What it does | Example |
|---|---|---|
| **Model** | Plain data. No UI, no logic beyond simple helpers. | `Stop`, `Trip`, `StopRequest` |
| **View** | SwiftUI layout only. Reads state from its ViewModel and forwards user actions to it. | `TripMapView` |
| **ViewModel** | Holds a screen's state and logic. Calls services, transforms models into what the view shows. | `TripMapViewModel` |
| **Service** | Talks to the outside world (MapKit search, directions, location). Shared by any ViewModel. | `RouteService`, `PlaceSearchService` |

### Why MVVM instead of MVC

- **It's how SwiftUI is designed.** SwiftUI views are lightweight and rebuild whenever state changes. That state has to live somewhere, and an `@Observable` ViewModel is the natural home for it. In MVC, the SwiftUI view ends up acting as both View and Controller, which gets messy.
- **Testable.** ViewModels are plain Swift classes with no UI, so we can unit test logic (filtering stops, building search requests) without running the app.
- **Easier to split across 4 people.** Every screen is its own View + ViewModel pair, so two people rarely edit the same file.

### Conventions

- ViewModels are `@MainActor @Observable final class`, named `<Screen>ViewModel`.
- A View creates its ViewModel with `@State private var viewModel = ...`.
- Views never call services directly. They go through the ViewModel.
- Small reusable pieces of UI (like `StopCard`) are just Views with no ViewModel. They take the data they display as input.

## How files are grouped: by feature

```
RoadTripApp/
├── App/                       App entry point + root TabView
│   ├── RoadTripAppApp.swift
│   └── ContentView.swift
├── Features/                  One folder per screen (View + ViewModel together)
│   ├── TripPlanner/           Home: choose start + destination
│   ├── DestinationSearch/     Search-as-you-type for the destination
│   ├── TripMap/               Route map with stops along the way
│   ├── StopFilters/           Choose stop types + max detour
│   ├── StopDetail/            Info for one stop, add to trip, directions
│   ├── SavedTrips/            List of saved trips
│   └── Settings/              App-wide preferences
└── Shared/                    Used by more than one feature
    ├── Components/            Reusable views: StopCard, CategoryBadge,
    │                          PlaceRow, StatusPill, .cardBackground()
    ├── Models/                Stop, StopCategory, StopRequest, Trip, Waypoint
    ├── Services/              TripSession, RouteService, PlaceSearchService,
    │                          SearchCompleter, LocationManager
    └── Utilities/             Formatters (travel time, distance, gas price)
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
| `StopCard` | Summary of a stop: name, reason, detour, price, open/closed | Trip Map, Stop Detail |
| `CategoryBadge` | A category's icon and name in its color | Stop Filters (and anywhere a category is shown) |
| `PlaceRow` | List row with title, optional subtitle, optional icon | Destination Search, Saved Trips, Trip Planner |
| `StatusPill` | Small colored tag (`Open`, `Closed`, `$2.94/gal`) | `StopCard` |
| `.cardBackground()` | Frosted background for things floating over the map | Trip Map (stop card, error banner) |
| `Formatters` | Travel time, distance, and gas price text | Trip Planner, `StatusPill` |

Each component has a `#Preview`, so you can see it in Xcode's canvas without running the app.

### Team rules

- **Need a row, badge, or card?** Check `Shared/Components/` first.
- **Building something new that another screen will also need?** Add it to `Shared/Components/` with a preview.
- **Changing an existing component?** Tell the group first, since it changes every screen that uses it.

## Views (brainstorm)

| Screen | Purpose | Status |
|---|---|---|
| **Trip Planner** | Home tab. Starts from current location; add, reorder, and delete multiple destinations. Shows per-leg and total drive time. | Working |
| **Destination Search** | Sheet with autocomplete search for the destination using `SearchCompleter`. | Scaffolded |
| **Trip Map** | Map with the route and stop markers. Tap a marker to see its `StopCard`, tap the card for details. | Route working; stops are sample data |
| **Stop Filters** | Sheet: pick categories (gas, coffee, fast food…) and max detour minutes. Produces `StopRequest`s. | Scaffolded |
| **Stop Detail** | Full info for a stop, "Add to Trip", "Directions in Apple Maps". | Scaffolded |
| **Saved Trips** | Saved tab. List of trips, swipe to delete, tap to reopen on the map. | Scaffolded (sample data) |
| **Settings** | Settings tab. Default max detour, show gas prices, avoid tolls. | Scaffolded |

### Navigation flow

```
TabView
├── Plan      → TripPlanner ──(sheet)──→ DestinationSearch
│                  └─(push)─→ TripMap ──(sheet)──→ StopFilters
│                                └─(push)─→ StopDetail
├── Saved     → SavedTrips ──(push)──→ TripMap
└── Settings  → Settings
```

### Ideas for later
- Stop list view (scrollable alternative to the map)
- Trip summary/itinerary before you leave
- Onboarding + location permission explainer

## Suggested work split (4 people)

| Person | Features |
|---|---|
| 1 | TripPlanner + DestinationSearch |
| 2 | TripMap (route drawing, real stops along the route) |
| 3 | StopFilters + StopDetail |
| 4 | SavedTrips (SwiftData persistence) + Settings |

Shared models and services are changed with a heads-up in the group chat, since everyone depends on them.
