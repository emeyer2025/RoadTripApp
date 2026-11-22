# AGENTS.md

Instructions for AI coding assistants working on RoadTripApp. People should read [README.md](README.md) first.

## Start here

1. Read the **Overview** and **Status and next steps** sections of `README.md`. They say what the app does, what's done, what's known to be missing, and what the team is working on now.
2. Pull the latest `main` before changing anything. Four people work in this repo.
3. Don't undo these decisions unless the team asks:
   - **Saved places, not saved trips.** The trip tables were removed on purpose (`supabase/migrations/20261030000000_saved_places.sql`).
   - **No gas prices.** MapKit doesn't provide them.
   - **REST, not GraphQL**, through the `supabase-swift` SDK.
   - **Anonymous login** through Supabase.

## What it is

An iOS app (SwiftUI + MapKit, iOS 18.5+) that finds food, gas, and coffee along a planned driving route and shows each stop's detour time. Saved places and settings live in Supabase (Postgres). The app is built like Apple Maps: a full-screen map with a bottom sheet that can't be dismissed.

## Building

- Open `RoadTripApp.xcodeproj` in Xcode. It downloads the `supabase-swift` package itself.
- The app won't compile without `RoadTripApp/App/Secrets.swift`. Copy `supabase/Secrets.swift.example` and fill in the URL and **publishable** key from the team. **Never commit `Secrets.swift`, and never use the Secret or `service_role` key.**
- The project uses folder-synced groups, so new files on disk join the target automatically. Don't edit `project.pbxproj` to add files.
- Swift language mode is Swift 5.

## Code rules

- **MVVM.** ViewModels are `@MainActor @Observable final class <Screen>ViewModel`. A view creates its own with `@State private var viewModel = ...`. App-wide state (`TripSession`, `MapHomeViewModel`, `SettingsStore`, `SavedPlacesStore`, `FeedbackStore`, `LocationManager`) is created in `RoadTripAppApp` and passed through `.environment`. `ConnectionMonitor` (online or not) is also created there, once; it isn't in `.environment` yet, so if a view needs it, add it there instead of making a second one.
- **Views never call services.** Only `SavedPlacesRepository`, `SettingsRepository`, `FeedbackRepository`, and `PlaceFactsRepository` talk to Supabase. Only the ViewModels, stores, and the search pipeline's `FactsAddingSource` call them.
- **Folders by feature.** A screen's View and ViewModel go in `Features/<Screen>/`. Anything used by two or more features goes in `Shared/` (Models, Services, Components, Utilities).
- **Check `Shared/Components/` before building UI.** Reuse `RecommendationCard`, `PlaceRow`, `CategoryBadge`, `StatusPill`, `.cardBackground()`, the loading placeholders, and the retry views.
- **Every network call needs a loading state and an error state.** Use the skeletons or `LoadingStatusRow` while loading, and `RetryStateView` or `RetryRow` on failure. Show errors with `error.userMessage` (`Shared/Utilities/UserFacingError.swift`), never raw error text.
- Match the existing style: short comments that say why, and plain names.
- Give each new view a `#Preview`. Use `.previewEnvironment()` when it needs the app's shared state.

## Backend rules

- **Schema changes go in a new file** in `supabase/migrations/`, named with a later timestamp. Never edit a migration that has already run.
- Migrations are applied with the **Supabase CLI**: `supabase db push --remote --dry-run` to see what would run, then `supabase db push --remote`. Each person runs `supabase login` and `supabase link --project-ref <ref>` once (the ref is the subdomain in `Secrets.swift`'s URL). A push changes the live project, so ask the team before running one. The SQL Editor still works for one-off queries.
- Every new table needs Row Level Security enabled, policies for each command, and explicit `grant`s to `authenticated`. "Automatically expose new tables" is off on purpose, and signed-out (`anon`) requests should get nothing.
- Put validation in the database with `check` constraints.
- After any backend change, update and run both test suites:
  - `supabase/tests/database_tests.sql`, run with `supabase db query --remote --file supabase/tests/database_tests.sql` or in the SQL Editor. It cleans up after itself.
  - `python3 supabase/tests/api_test.py`, which reads the key from `Secrets.swift` and hits the live project.

## Testing

- App unit tests: `RoadTripAppTests` (Swift Testing), run with **Cmd+U** in Xcode.
- Backend tests: see above.
- If you change loading, timeout, settings, or trip logic, add or update a unit test.

## Git

- Work on a branch and open a pull request into `main`.
- Don't commit `Secrets.swift`, `xcuserdata/`, or build output (`.gitignore` covers them).

## When you finish

- Update the **Status and next steps** section in `README.md`: move finished work to **Done**, and add or remove items in **Known limitations** and **Next up**.
- If you changed the backend, screens, or how loading and errors work, update that README section too.
