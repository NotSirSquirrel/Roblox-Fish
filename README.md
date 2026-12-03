# Cozy Fishing (working title)

A cozy Roblox fishing and collecting game. Cast, wait for a bite, win a timing
mini-game, reel in a fish, then sell it or keep it for your collection book.
Coins buy better rods, bait and boats, which open new zones.

Everything is code-first: the UI is built in Luau, the world is generated from
built-in parts and terrain, and every fish, zone, rod, bait, boat, cosmetic and
event is a row in a data table.

## Setup

1. Install [Rokit](https://github.com/rojo-rbx/rokit), then install the pinned
   toolchain (Rojo, Wally, Selene, StyLua, Lune, luau-lsp):

   ```bash
   rokit install
   ```

2. Run the checks (the same ones CI runs):

   ```bash
   stylua --check src tests
   ```

   ```bash
   selene src
   ```

   ```bash
   lune run tests/run.luau
   ```

   Selene downloads the Roblox API on first run (`selene generate-roblox-std`).
   To lint the tests, copy the generated `roblox.yml` into `tests/` and run
   `selene .` from inside `tests/`.

3. Play in Studio: run `rojo serve`, open an empty Baseplate in Roblox Studio,
   connect with the Rojo plugin, then press Play. The world is generated when
   the server starts. Enable **Game Settings > Security > Studio Access to API
   Services** to test saving.

`wally install` is only needed once packages are added to `wally.toml`
(there are none yet).

## Structure

```text
src/
  shared/                 -> ReplicatedStorage.Shared
    Types.luau            shared types (data rows, profile, remote payloads)
    Config.luau           tunable numbers (timings, caps, rate limits)
    AssetIds.luau         every placeholder asset id (icons, meshes, sounds)
    MonetizationConfig.luau  game pass / developer product ids (placeholders)
    Data/                 data tables: Fish, Zones, Rods, Baits, Boats,
                          Rarities, Variants, Weather, Events, Cosmetics
    Logic/                pure, unit-tested game rules (no Roblox APIs)
    Net/                  remote names and argument validators
    Util/                 small helpers (Signal)
  server/                 -> ServerScriptService.Server
    init.server.luau      bootstraps Systems in a fixed order
    Systems/              services: data, fishing, shop, events, world, ...
  client/                 -> StarterPlayer.StarterPlayerScripts.Client
    init.client.luau      bootstraps Controllers
    Controllers/          state, input, UI mounting
    UI/                   all screens, built in code
tests/                    Lune test runner + *.spec.luau files
```

The rule of thumb: **rules live in `shared/Logic`** (pure functions, tested
with Lune), **the server applies them** (it never trusts the client), and **the
client only displays state and sends requests**.

Tests run outside Roblox with [Lune](https://lune-org.github.io/docs).
`tests/run.luau` builds a fake instance tree that mirrors the Rojo layout, so
modules keep using normal `require(script.Parent.X)` calls.

## How it plays

- **Cast**: hold your rod (slot **1**; press 1 again to put it away), then
  hold the left mouse button, the **Cast** button (phones) or gamepad R2. A
  power bar fills; let go to cast straight ahead of your character, further
  the longer you held. The bobber flies out in an arc and splashes down.
- **Reel**: when a fish bites, a needle sweeps a bar. Press (click, tap, Space,
  gamepad A) while it is inside the green zone to fill the catch meter.
  Misses and button-mashing drain it. Harder fish have smaller, faster zones.
- **Keep or sell**: fish go to your bag. Sell at the Sell stall or from the bag
  (B); press **Keep** to protect a fish from Sell All.
- **Upgrade**: 8 rods (luck, control, max weight), bait (luck, bite speed,
  rarity boosts) and boats in Gear (G). Each rod has its own model built from
  parts (`shared/Visual/RodModel.luau`), shown as a 3D preview in Gear, and
  swings when you cast, bite and reel (`client/Controllers/RodAnimator.luau`,
  code-driven, no animation assets). Rods can also be bought in Shop > Rods,
  and the rod's hotbar slot (key **1**, bottom centre) shows its picture; the
  default Roblox backpack bar is hidden.
- **Explore**: five zones sit side by side on one island: Willow Cove, Mossy
  Marsh, Misty Lake, Coral Lagoon and Starfall Bay. A glowing gate blocks the
  way into each locked zone; walk up to it and hold **Unlock** (coins and a
  level, plus a boat for the last two). Unlocked zones are also reachable from
  Gear > Zones > Travel.
- **Collect**: the collection book (C) tracks species, variants (Normal, Giant,
  Shiny, event-only Festive), best weights and where to find each fish.
- **Events**: weekly events add limited fish, a Festive variant, bonus luck, a
  server-wide community goal with a reward and a leaderboard.

## Systems at a glance

| Concern | Where |
| --- | --- |
| Bite roll (weighted rarity, luck, bait boosts, variants, weight) | `shared/Logic/FishRoll.luau` |
| Luck sources and caps (paid luck capped) | `shared/Logic/Luck.luau` |
| Mini-game (seeded, replayed by the server) | `shared/Logic/MiniGame.luau` |
| Fishing state machine (cast, bite, reel, timeout) | `shared/Logic/FishingSession.luau` |
| Prices, XP and level curve | `shared/Logic/Economy.luau` |
| Zone unlock rules | `shared/Logic/ZoneUnlock.luau` |
| Weekly event schedule | `shared/Logic/EventSchedule.luau` |
| Time of day and weather (shared clock) | `shared/Logic/Environment.luau` |
| Every profile change (buy, sell, equip, grant) | `shared/Logic/ProfileOps.luau` |
| Save format, defaults, migrations | `shared/Logic/ProfileSchema.luau` |
| Session-locked saving with retries | `server/Util/ProfileStore.luau`, `server/Systems/DataService.luau` |
| Remote validation and rate limits | `server/Systems/RemoteService.luau`, `shared/Net/Validate.luau` |
| Purchases (ProcessReceipt, passes) | `server/Systems/MonetizationService.luau` |
| Placeholder world from data (island, zones, gates) | `server/Util/WorldBuilder.luau`, `server/Systems/WorldService.luau` |
| Rod models and animation | `shared/Visual/RodModel.luau`, `client/Controllers/RodAnimator.luau` |

### Security model

The client sends only intents: a cast target, a list of press times, and
buy/sell/equip requests by id. The server checks every argument's type and
range, rate-limits every remote per player, picks the bite time and the fish
itself, never tells the client which fish is on the line, and re-scores the
mini-game from the seed it chose. Press times later than the real elapsed time
are rejected, so the mini-game cannot be finished faster than real time.
A win submitted faster than a person could react is treated as an escape.
Known limit: a script that knows the seed can still play the mini-game
perfectly at human speed. That only bypasses skill (like the AutoReel pass,
but more reliable); it cannot change which fish was rolled, which stays on the
server and uses an RNG the client never sees.

### Saving

Profiles are stored as `{ data, lock, savedAt }`. Loading claims a session
lock with `UpdateAsync`; another server holding a fresh lock causes retries
with exponential backoff and then a kick (never a blank profile). Saves only
write while this server still owns the lock. Autosave runs every 60 seconds,
and `BindToClose` saves everyone in parallel. Old saves are upgraded by
numbered migrations in `ProfileSchema`. Developer product grants are
idempotent per `PurchaseId` and are saved before `PurchaseGranted` is
returned.

## Testing

`lune run tests/run.luau` runs every `tests/**/*.spec.luau`. Pass a filter to
run a subset, for example `lune run tests/run.luau FishRoll`. Tests cover the
pure logic, the data schema, and `ProfileStore` against an in-memory mock
DataStore (session locks, stale locks, lost locks, retries).

Things that need Roblox to run (remotes, DataStores, UI, the generated world)
are not covered by these tests; see [docs/STUDIO_CHECKLIST.md](docs/STUDIO_CHECKLIST.md).

### Studio self-test

When you press Play in Studio, `src/server/Dev/SelfTest.luau` prints a
PASS/FAIL report to the Output window. It checks the generated world (water,
shore, dock, spawn, stalls, cast hitbox) and the real server fishing path (cast,
bobber, line, reel in, no-rod refusal). It moves your character to the dock and
back and makes one cast that is reeled in straight away; nothing is spent or
granted. It never runs in a live server. Set `Config.SELF_TEST_IN_STUDIO =
false` to turn it off.

## Adding content

No new code or 3D models are needed for any of these. After editing data, run
`lune run tests/run.luau Schema` to validate it.

### Add a fish

Add a row to `src/shared/Data/Fish.luau`:

```lua
{ id = "AmberPerch", name = "Amber Perch", rarity = "Uncommon", zones = { "WillowCove" },
  times = { "Dusk" }, weather = { "Rain" }, basePrice = 15, minWeight = 0.5, maxWeight = 3,
  icon = "AmberPerch", description = "Glows like honey at sunset." },
```

- `times` and `weather` are optional: leave them out for "any".
- `eventId` (optional) makes the fish catchable only while that event runs.
- `icon` is a key into `AssetIds.FishIcons`. Until an image is uploaded, the UI
  draws a generated icon in the rarity colour.

### Add a zone

Add a row to `src/shared/Data/Zones.luau` with unlock rules (level, coins,
optional boat) and a `world` block (position, water size, materials, colours).
The server builds the water, shore, dock and props from that block when it
starts. Then give the zone some fish: the schema check requires every zone to
have at least one Common fish that can be caught at any time and in any weather.

### Add an event

Add a row to `src/shared/Data/Events.luau`: an `anchorUnix` start time (UTC),
`periodHours` (168 = weekly), `durationHours`, bonus luck, event-only variants,
an optional community goal and leaderboard flag. Add fish with
`eventId = "<your event id>"` for limited fish.

### Add a rod, bait, boat or cosmetic

Add a row to the matching file in `src/shared/Data/`. Cosmetics sold for Robux
reference a key in `MonetizationConfig.Products`.

## Monetization

Ids for game passes and developer products live only in
`src/shared/MonetizationConfig.luau` (placeholders set to `0`, which disables
the purchase). Purchases are cosmetic or convenience, plus a small, capped and
expiring luck boost: paid luck can never exceed `Config.MAX_PAID_LUCK`, and
nothing bought skips level requirements for rods, boats or zones.
