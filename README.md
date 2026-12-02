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
