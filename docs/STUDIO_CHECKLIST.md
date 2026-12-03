# Studio and Blender checklist

Everything in this repo was written and unit tested outside Roblox. These are
the steps, in order, to verify it in Studio and to replace placeholders with
art. Tick them off as you go.

## 1. First run in Studio (no art needed)

- [ ] Install the toolchain: `rokit install`.
- [ ] Open an empty **Baseplate** place. Delete the default `Baseplate` part
      and `SpawnLocation` (the server builds its own world and spawn).
- [ ] Install the Rojo Studio plugin, run `rojo serve`, click **Connect**.
- [ ] Game Settings > Security: turn on **Studio Access to API Services**
      (otherwise saving falls back to memory and a warning is printed).
- [ ] Press **Play**. Expect: no red errors in Output; the line
      `[Data] ...` must not appear (that means a data table is invalid).
- [ ] The bottom-left of the screen shows the build number (it should match
      `Config.BUILD`), and Output prints `[CozyFishing] build ...`.
- [ ] The world appears: one island with five zones in a row along +X
      (Willow Cove at the origin, then Mossy Marsh, Misty Lake, Coral Lagoon,
      Starfall Bay), each with water, shore, dock, stalls and props.
- [ ] You spawn at the foot of the Willow Cove dock. No tall grass.
- [ ] Walk east: a glowing gate with a sign blocks Mossy Marsh. Hold
      **Unlock** with too few coins: an error toast. With enough: the gate
      disappears for you and you can walk through.
- [ ] Try to get past a locked gate (jump, climb): within a second you are
      sent back with a "locked" message.
- [ ] The rod in your hand is a multi-part model; Gear > Rods shows a 3D
      picture of every rod; buying and equipping a rod changes the model.
- [ ] The rod swings back and forward on cast, dips on a bite, lifts on each
      reel press and on a catch. If it points down or backwards, flip the sign
      in `RodModel.grip`.
- [ ] Lakes are real terrain water (waves, see-through, you can swim) in
      every zone; the self-test shows no "lake has water" failures.
- [ ] Hold the mouse (or the Cast button): a power bar fills and the rod
      leans back; release: the rod whips, the bobber arcs out ahead of you
      (short hold = close, long hold = far) and splashes.
- [ ] Reeling in before a bite (Cast button while waiting, or putting the
      rod away) shows no popup.
- [ ] The mini-game's time bar shrinks to nothing and stays inside its panel.
- [ ] A rock ridge runs around the whole island; you cannot walk off it.
- [ ] The hotbar slot left of Cast shows the rod's picture; 1 / click / tap
      takes the rod out and puts it away; the default backpack bar is gone.
- [ ] Shop > Rods shows a picture, stats and Buy/Equip for every rod.
- [ ] Collection book tabs (one per zone) all fit inside the window.
- [ ] The self-test report in Output (and on screen, right side) shows
      0 failed.

## 2. Core loop

- [ ] HUD shows coins (50), Level 1, bag 0/25, zone/time/weather.
- [ ] Walk to the end of the dock, click the water: the bobber and line appear.
- [ ] After a few seconds the mini-game opens. Clicks, taps, Space and
      gamepad A register presses; Space does not make you jump.
- [ ] Winning shows the catch popup (icon, name, rarity, weight, price, NEW!).
- [ ] Losing shows "It got away..."; ignoring the bar shows "Too slow!".
- [ ] The **Cast** button casts in front of you; while waiting it reads
      "Reel in" and cancels.
- [ ] Bag (B): sell one fish, Keep one, Sell All keeps the kept fish.
- [ ] Collection (C): caught fish show in colour, others as "?" silhouettes.
- [ ] Gear (G): buy Worm packs; rods/boats show level requirements.
- [ ] Walk to the Shop and Sell stalls: the prompts open the right windows.
- [ ] Day/night cycles over ~20 minutes; weather changes every 6 minutes
      (fog visibly thickens).

## 3. Saving

- [ ] Catch a fish, stop, Play again: coins, bag and collection persist.
- [ ] Start a **2-player local server** (Test > Clients and Servers). Both
      players fish independently; leaderstats show Coins and Level.
- [ ] Stop the server while a player is fishing: no errors from
      `BindToClose`; data is there on the next run.
- [ ] (Optional) In two Studio sessions with the same account, the second
      join should wait and then kick with "Could not load your data" while
      the first holds the session lock.

## 4. Exploit checks (Studio command bar on the client)

- [ ] Fire `Remotes.SubmitReel` without a bite: returns `NotReeling`.
- [ ] Spam `Remotes.Cast`: returns `RateLimited` after the burst.
- [ ] Send `SubmitReel` with fake perfect press times right after a bite:
      rejected (times later than real elapsed time), the fish escapes.
- [ ] Cast at a point far away or not on water: `TooFar` / `NotWater`.
- [ ] Press 1 to put the rod away: casting shows "Equip your fishing rod first";
      putting it away while fishing reels in.
- [ ] The lake is visible from spawn (water, sand shore, dock), with no tall grass.
- [ ] Cast into Misty Lake before unlocking it: `ZoneLocked`.

## 5. Monetization (after creating products on the website)

- [ ] Create the game passes (AutoReel, ExtraBag) and developer products
      (StarterPack, LuckyCharm, CoinsSmall, RodSkinAurora,
      CatchEffectSparkle) on the Creator Dashboard.
- [ ] Put their ids into `src/shared/MonetizationConfig.luau` (only file).
- [ ] Test purchases in Studio (test purchases are free): coins/cosmetics
      granted once; buying the Starter Pack hides it; Lucky Charm adds time
      instead of stacking; AutoReel button appears in the mini-game.

## 6. Events

- [ ] Temporarily set `anchorUnix` of `MoonlitFestival` in
      `Data/Events.luau` to a few minutes ago, Play: the event banner shows,
      Lunar Koi / Paper Lantern Goby can be caught, Festive variants appear.
- [ ] After ~1 minute the community goal total and leaderboard update.
- [ ] Revert `anchorUnix`.

## 7. Blender (Phase 3, only when you say "start phase 3")

Low-poly models to replace placeholders, in priority order. Keep each under
~2k triangles, one material where possible, real-world scale (1 stud = 0.28 m).

1. Fishing rod (handle, reel, rod, tip attachment point).
2. Bobber (two-tone sphere with a stick) and recolourable variants.
3. Dock (planks, posts, ladder).
4. Rowboat and Skiff.
5. Shop/sell stall with awning.
6. Props: tree (2-3 variants), rock (3 variants), lantern, reeds.

## 8. Swap in the art (Phase 4, only when you say "start phase 4")

- [ ] Import models into `ServerStorage/Assets` named `Dock`, `Tree`,
      `Rock`, `Lantern`, `ShopStall` (each with a PrimaryPart). The world
      builder uses them automatically instead of the placeholder parts.
- [ ] Upload fish icons; put their `rbxassetid://` ids in
      `AssetIds.FishIcons` (key = the fish's `icon` field).
- [ ] Put sound ids in `AssetIds.Sounds`.
- [ ] Re-run sections 1-3, then publish.
