# Cluster News — Flutter App

Cluster News (formerly Clustez) is a Flutter news aggregation app for iOS and
Android. This is the mobile client. The backend lives in the private `clustez`
repo (Node/TypeScript, Next.js, Supabase, Vercel).

## Repos
- **This app:** `Aramide-TechExpert/cn-app` (PUBLIC on GitHub — free macOS CI)
- **Backend:** `Aramide-TechExpert/clustez` (private; use `github.com` alias)
- GitHub account: **Aramide-TechExpert** — never use stackdbase accounts here

## Current state (as of 2026-11-19)
- **TestFlight build 40** in CI pipeline (just pushed); build 39 confirmed good
  by owner on device
- Both iOS (TestFlight) and Android (Play internal track) ship from CI
- Flutter **pinned to 3.32.8 / Dart 3.8.1** at `~/development/flutter` (Mac);
  macOS 13 Ventura cannot run later Flutter — do NOT upgrade past 3.32
- For iOS deploy on Mac, flutter run is dead (Xcode 15.2 vs iOS 26.6);
  use: `flutter build ios` → IPA → `pymobiledevice3` install

## ⚠️ Critical rule — Feed tab is untouchable
**NEVER modify `DiscoverPage` (`lib/features/discover/discover_page.dart`) for
push notification landings.** A previous attempt (v4, commit `cbc4321`) routed
push landings onto the real `DiscoverPage` with pinned stories — it broke the
Feed tab on device (heading slides gone, feed not repopulating, one story stuck
as the hero). It was reverted immediately (commit `8082fa6`).

Root cause: a landing stacked inside the Feed shell branch persists on the branch
stack — switching tabs and back shows it again. Any push landing that modifies
`DiscoverPage` risks the owner's most-guarded screen.

**Rule:** iterate push landings ONLY on screens outside `DiscoverPage`. The
`/story/:id` and `/digest` routes already handle this correctly.

## 🔒 Push notification landings — LOCKED templates (v6, owner spec 2026-11-25)
This is the SINGLE source of truth (STATUS.md points here). Two fixed
templates; never add bespoke variants, never move them back into a shell branch.

**Routing:** BOTH landings are **top-level routes** (root navigator) — NOT
inside any shell branch. A landing inside the Feed branch persists on that
branch's stack and makes the Feed tab show the stale landing (broke the Feed
tab in v4 AND build 46/48). The footer tabs are drawn by the shared
`LandingBottomNav` (`lib/features/shell/app_bottom_nav.dart`), which renders the
same five destinations as the shell and routes via `context.go` — so the footer
shows on landings WITHOUT touching the Feed branch.

**Header (both):** the shared `landingHeader(...)` (`lib/features/story/
landing_header.dart`) — a brand-coloured eyebrow over a bold title + search
action, so each landing reads as "occupied" like the Home/Feed tabs, not a bare
back button. Never hand-roll a `SliverAppBar` on a landing.

**Filters (owner 2026-12-12):** both landings carry the shared `FeedViewButton`
(Mixed/Magazine/Grid/List) in the header, reusing `feedViewSliver`
(`lib/features/feed/widgets/feed_filters.dart`) — **Mixed keeps each landing's
LOCKED layout** (single: slider+pairs; digest: planFeedRows); the other views
render the image group through `feedViewSliver`. The single landing ALSO carries
`FeedTimeButton` (re-queries "More News" via `_loadMore(since:)`); the **digest
has NO time filter** (it's a fixed pushed set — nothing to narrow). `FeedView`
lives in `feed_filters.dart` (NOT discover_page) so landings never import
DiscoverPage. Enforced by `push_landing_template_test.dart`.

**Both landings are now ONE continuous Feed-rhythm stream (owner 2026-12-12)** —
NOT a bespoke hero/slider/pairs template. The old mix of four layouts read as
"odd dynamism"; the landing now looks and scrolls exactly like the Feed tab,
seeded with the pushed content, and **scrolls infinitely** (so it's engaging and
is the **ad placement surface** — interleave an ad row into `rows` when Phase-1
ads ship). It is still a **top-level route**, never the real `DiscoverPage`, so
the Feed-tab bug can't return.

- **Single push** → `/story/:id` → `StoryPage`:
  0. **Header** — `landingHeader(eyebrow: 'Top Story', title: <source>)` + the
     shared `FeedViewButton` + `FeedTimeButton`.
  1. **Hero** — the pushed story as `newsFeedCard(0)` (T1 card if it has no
     photo — owner Option 2, 2026-12-12).
  2. **Full Coverage** strip — only when the story belongs to a cluster.
  3. **Infinite feed** — the user's personalised feed below the hero via
     `planFeedRows` + `newsFeedCard(i+1)` / `feedPairRow` (the `+1` keeps the
     pushed story the only hero), paginated with a cursor + scroll-to-load-more
     (`_fetchFeed(append: true)`). `FeedTimeButton` re-queries it.
  4. **"More headlines"** — no-photo stories pooled via `splitForHeadlines` +
     `moreHeadlinesBlock` (standing order), never a lone placeholder card.
- **Digest (multi-push)** → `/digest?ids=` → `DigestPage`: same stream, seeded
  with the pushed GROUP first, then the same infinite personalised feed
  (`[...articles, ..._more]` → `planFeedRows`), `FeedViewButton` only (no time
  filter — the group is fixed), trailing `moreHeadlinesBlock`.

**No-photo rule on landings (owner 2026-12-05):** the standing order applies
here too — a no-photo story is NEVER a large/Featured card and never leads.
`newsFeedCard`/`feedCard` now return the T1 `ListCard` for any imageless story
(the old `FeaturedCard`-for-no-photo branch is gone), so the lead/hero is always
an image card; imageless stories sit in the trailing "More headlines" block. The
one unavoidable exception is a single-push whose OWN pushed story has no image —
it still shows as the hero (it's the subject), rendered as the clean T1 card, not
a big placeholder.

Both share the footer via `LandingBottomNav` and the destinations/routes in
`kAppNavDestinations` / `kAppNavRoutes` (also used by `ScaffoldWithNav`), and the
header via `landingHeader`.

**Enforcement:** `test/push_landing_template_test.dart` asserts these invariants
at the source level (shared chrome, hero, slider, pairs tail, no `DiscoverPage`
import, top-level routing). CI fails if a landing drifts from this spec — keep
the test and this section in lockstep.

## Feed template — single source of truth
`lib/features/feed/widgets/feed_pattern.dart` contains ALL card logic:
- `newsFeedCard(i, article)` — Feed tab's card cycle (Overlay hero at i=0, then
  Wide/Default/Overlay/Split/Magazine/Split at i%6)
- `planFeedRows(items)` — groups into singles + periodic 2-up compact pairs
- `feedPairRow(context, row)` — the 2-up pair widget
- `newsFeedFlushBelow(rows, i)` — band gap decision

**All story-list surfaces must use this template** (owner ruling 2026-10-27).
Never introduce a bespoke card cycle on any new surface — add new surfaces to
`feed_pattern.dart` instead.

## 🔒 STANDING ORDER — no-photo stories go to small/list rows only (2026-12-05)
A story with **no usable photo** must **never** fill a big/hero/overlay/
bento/wide/magazine slot — a text-only card in a large image cell deforms the
whole feed. `feed_pattern.dart` enforces this: every image variant is gated
`a.hasImage ? ImageCard : ListCard/FeaturedCard`, and `newsFeedCard` returns
Featured/List for imageless stories **before** the `i==0` hero check — so a
no-photo story is never the Overlay hero. Keep it that way.
The no-photo card is the **T1 text card** = `ListCard` (card_variants.dart):
`SourceChip` (source-tinted initial) + source name header → `SignalRow` badges
→ headline → blurb → time·read footer (`SourceLine(showSource:false)`). The
branded cover tile (`_brandedCover`) is ONLY for an image that EXISTS but fails
to load, not for known-imageless stories.

**Pooled "More headlines" block (browsing feeds only):** on the Home "Latest"
feed and the Feed tab's mixed view, no-photo stories are pulled OUT of the card
cadence entirely and listed together in a trailing **"More headlines"** block
(`splitForHeadlines` + `moreHeadlinesBlock` in `feed_pattern.dart`) — so image
cards never have a lone text row wedged between them. Image-bearing stories keep
the exact same row planning / video interleave. The push-notification landings
(`/story`, `/digest`) and cluster "Full coverage" do **NOT** pool — they keep
their LOCKED layout and still render no-photo stories inline via `ListCard`.
`planFeedRows` itself is unchanged (landings depend on it). The web is left as-is
(owner ruling 2026-12-05: app-first, don't let the web dilute the app).

## Architecture
```
lib/
├─ main.dart / app.dart / config.dart
├─ router.dart          ← GoRouter: 5-tab StatefulShellRoute + top-level routes
├─ theme/               tokens (ClusterNewsColors ThemeExtension) + AppText
├─ models/              Article, FeedPage, StoryCluster, TrendingTopic
├─ data/                api_client (Dio → /api/v1) + Riverpod providers:
│                       feed · auth · engagement · discover · saved · watch
├─ utils/               format · link_out · interleave · source_regions
└─ features/
   ├─ shell/            ScaffoldWithNav (5-tab footer)
   ├─ feed/             HomePage (tab 1) + StackFeedPage (Reel tab 3)
   │   └─ widgets/      feed_pattern · card_variants · overlay_card · magazine_card
   ├─ discover/         DiscoverPage (Feed tab 2) + ClusterDetailPage + TopicPage
   ├─ story/            DigestPage (multi-push) + StoryPage (single-push)
   ├─ briefing/         BriefingPage (tab 5)
   ├─ clusters/         ClustersPage (tab 4)
   ├─ auth/             SignInPage
   ├─ onboarding/       OnboardingPage + SetupFlowPage (hard-gated on signup)
   └─ you/ saved/ search/ settings/ alerts/ insights/ ...
```

## Router rules (router.dart)
- **Shell branches** (footer visible): `/` Home, `/discover` Feed, `/stack` Reel,
  `/clusters` + `/cluster/:id`, `/briefing`
- **Top-level routes**: `/story/:id` + `/digest` (push landings — footer drawn by
  `LandingBottomNav`, see locked spec above), `/sign-in`, `/search`, `/saved`,
  `/settings`, `/you`, `/interests`, `/watchlists`, `/alerts`, `/topic/:slug`, `/setup`
- Hard setup gate in `redirect`: signed-in users without `setup_complete=true`
  are always routed to `/setup`

## State management
Riverpod throughout. Key providers:
- `feedControllerProvider` — the Feed tab's article list
- `engagementProvider` — likes + bookmarks (Supabase RLS, keyed by `dbId`)
- `apiClientProvider` — `ApiClient` (Dio, talks to `/api/v1`)
- `currentUserProvider` — Supabase auth user

## Backend connection
- API base URL set via `--dart-define-from-file=env.json`
  (`{"API_BASE_URL": "https://..."}`)
- Supabase keys also in `env.json`
- Backend repo `clustez` → `almanac/` for living docs

## CI / TestFlight
See `CI.md` and `IOS_TESTFLIGHT.md`. CI runs on GitHub Actions (macOS runner,
free because repo is public). Every push to `main` triggers a build. Tell the
owner the build number when asking them to test — TestFlight processing lag
means they may still be on the previous build.

## Key decisions / gotchas
- `hasPlayableVideo` ≠ `hasVideo` — only `hasPlayableVideo` is safe for inline play
- `throttleVideoCards` caps video cards at ~1 per 10 items to prevent autoplay
  overload
- `_worldwideFlagships` Dart set + `source_overrides` Supabase table enforce major
  outlet presence on the default Worldwide feed without user preferences
- `viaEdge` transport lane (Supabase Edge Function) proxies WaPo feeds
- Mac browser lane (Playwright + launchd) handles USAT/ESPN; if owner's Mac is
  off for days, those sources go dark temporarily
- Supabase `missing_urls(urls text[])` RPC keeps egress at ~0.9 MB/run (was 2 MB+)
