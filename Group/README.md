# Eclipse Luna Group Convoy — 3×3 chunks

Eight Turtles normally build one **48×48 block, nine-chunk region** at a time, optionally extending by one neighboring chunk strip when at least four workers would otherwise be idle. This release migrates the eight-worker compact Fleet edition for the current blueprint and origin (X mod 16 = 6, Z mod 16 = 8, original SingleDock prefix 526). The 21 nonempty regions have 57 capacity-limited material waves. All eight workers remain members of the group, including those with no blocks in a particular wave.

## 1. Prepare the existing fleet

1. Pause the existing Fleet (P). Keep the luna_fleet_host_state.*, luna_fleet_worker_state.* and original SingleDock checkpoint files.
2. Label any unlabelled Turtle before breaking/moving it. Stop the old programs completely using Ctrl+T. Gather all eight in their currently configured compact parks. Empty their inventories; previously loaded material is recalculated from available stock. Each Turtle needs enough starting fuel (one coal block is sufficient at these parks). Do not run the old fleet concurrently.
3. Keep the existing GPS hosts and wired inventory network loaded. The old dock remains in place. Old fleet registrations, origin, stores and park coordinates are automatically imported. Old worker cursors are individually read and preserved; the new planner excludes their committed blocks.

## 2. Install — reuse existing filenames and startup files (recommended)

On host 6945, after stopping the old dashboard:

    delete luna_fleet_host.lua
    wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Host/luna_group_host.lua luna_fleet_host.lua
    luna_fleet_host setup GATHERED
    luna_fleet_host run

On each of the eight parked Turtles, after stopping the old startup loop:

    delete luna_fleet_worker.lua
    wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Turtle/luna_group_worker.lua luna_fleet_worker.lua
    luna_fleet_worker setup 6945 GATHERED
    reboot

Retaining the installed filenames allows the existing Fleet startup files to continue working. Alternatively install the programs under their new names and use the respective Group startup.lua files included in this folder. Never delete checkpoint files. If using the new program names, the corresponding setup/run commands use luna_group_host and luna_group_worker.

Once all eight are READY, the dashboard displays the imported block count. Press S to start.

## 3. Group operation

- **LOAD:** one Turtle at a time uses the shared chest under a durable exclusive lease. It returns unused material, obtains the exact manifest for its upcoming wave and fuel, returns to its assigned park, and waits. The others cannot leave for the build until all eight have finished loading.
- **UP/MOVE:** all ascend to different safe altitudes (Y227–234 for the example origin). The host synchronizes every eight horizontal blocks; no Turtle proceeds until all eight have reached the same formation waypoint. The player must follow the convoy or ensure the route is loaded.
- **ARRIVAL GATE:** after the convoy reaches a new region, the host pauses before ALIGN and displays LOAD 9 CHUNKS / S. Load the nine displayed chunks, then press S. Within the same region, subsequent material waves stop again only when a neighboring strip is added (LOAD 12 CHUNKS / S).
- **ALIGN/DOWN/BUILD:** each Turtle aligns above a disjoint work rectangle, descends and works bottom-up. Idle workers share the current wave's work; with at least four initially idle workers, eligible helpers may also work in one adjoining chunk strip. Previously committed blocks are excluded and any already matching block is accepted without replacing it. An unexpected block stops the worker instead of being dug.
- **UPBACK/ALIGNBACK/MOVE/PARK:** all wait for the other workers before returning in formation to the compact parks, then the next wave begins.
- **CLEANUP:** unused material is returned to the chest and each worker parks. The dashboard completes only after all eight are finished.

The dock, storage network, all GPS hosts and the host computer must remain loaded even while the convoy is away. There is no automatic chunk-loading mechanism, and a single loaded chunk cannot sustain all nine build chunks or flight routes. Keep the height corridor clear. The region gate helps when relocating chunk loaders. At any point P pauses the group and S resumes. A disconnected worker blocks the next barrier, preserving group coherence rather than allowing individual Turtles to wander ahead.

If an interrupted material pickup needs repair, pause the group and on the lease owner directly above the dock run luna_fleet_worker recover (or luna_group_worker recover if using the new filename). Do not clear the dock or the checkpoint files. The command returns its cargo, restores only the pending material manifest, and preserves its construction cursor.

## Validation

Local Lua tests cover strict legacy serialization, grouped loading, collision-checked formation movement, eight-block travel barriers, disjoint 3×3 construction strips, finite fuel, old per-sector checkpoint import, power loss during pickup/placement and the region-arrival confirmation gate. Live Tekkit SMP testing remains necessary.

## Advanced Ender Pocket Computer remote

Update only the host program, then pause/exit the dashboard and authorize the Pocket Computer's exact ID:

    luna_fleet_host remote 6953
    luna_fleet_host run

The host displays a private eight-digit pairing code. Do not share that code; the ID and code limit access but Rednet is not encrypted. On the Pocket Computer:

    wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Remote/luna_group_remote.lua luna_remote.lua
    luna_remote setup 6945 YOUR_PAIR_CODE
    luna_remote

S starts/resumes; P pauses; R refreshes; 1–8 displays specific workers, 0 returns to the overview. The start/pause buttons are also clickable. The host rejects stale repeated command numbers; unconfirmed requests are displayed rather than silently retried. The display shows the current 3×3 chunk bounds, wave, live progress, GPS and details, including the arrival gate. Host ID/code and current command number are saved on the pocket. The workers and their startup files are unchanged. Revoke access on host with luna_fleet_host remote off. Pairing again generates a fresh code.

## Automatic lower parking and centralized worker updates

To reduce serial docking flights, stop the paused host dashboard, install the current host and worker programs once, then queue a lower parking height:

    luna_fleet_host parkheight 166
    luna_fleet_host run

Press S to resume. After the next LOAD or PARK barrier, all eight will lower their existing parking columns together. The original X/Z coordinates and the dock do not change. The local dock route is now two blocks above the higher of park/dock; the group still climbs to its separated high-altitude flight lanes together. Keep the eight vertical parking columns clear and the area between the dock and parks clear at Y166–168. A blocked column stops safely without digging.

For all **future** worker program updates, pause the host first, exit the dashboard and run:

    luna_fleet_host updateworkers

The host downloads the fixed public project worker file, verifies its Lua syntax, size and byte checksum, and sends the update request to all eight configured IDs. Each loaded worker pauses safely, downloads the exact matching file, checks and swaps only its program (not checkpoint files), acknowledges and reboots if changed. Already current workers report ALREADY; unavailable workers report OFFLINE after the timeout and can be retried later. Known default startup scripts gain recovery for an interrupted file swap. Updater support requires one initial manual installation of this version on each worker. Keep the existing startup files and program filenames; never delete the state files. Resume only after all desired workers have acknowledged and reconnected.


## Balanced and adjacent-chunk work allocation

Install the latest host program while the group is paused, then use the centralized updater:

    luna_fleet_host updateworkers
    luna_fleet_host run

Wait for the eight workers to reconnect before pressing S. Update the Pocket Computer program once as well (the saved pairing remains unchanged); it now displays the actual 9- or 12-chunk bounds. Exit the Pocket program and, using the existing installed name, run:

    delete luna_remote.lua
    wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Remote/luna_group_remote.lua luna_remote.lua
    luna_remote An old pocket can pause the group but cannot start an expanded wave. Existing startup files and checkpoints stay in place.

On an existing build, the current wave completes with its original assignments, material manifests and cursors. The next wave begins the new allocation automatically. A new build uses balanced assignments from wave 1.

Otherwise idle workers split busy workers' existing tasks into non-overlapping rectangles within the active 3×3 chunk region. When **at least four workers would originally have no task**, helpers may take eligible blocks from one directly adjacent row or column of chunks (maximum 3×4 or 4×3, twelve chunks). The extra tasks come from the first material wave of a future neighboring region. The remaining helpers share current-region work. If there is no suitable neighboring work, the group stays in its current 3×3 region. The plan reserves exact blocks so that future waves cannot build them twice. Borrowed columns are avoided during later movement; a safe overhead route is used when necessary. All workers load their own exact materials before departure, use separate flight lanes and synchronize on every movement barrier.

Whenever the group extends its work area, the host and updated pocket display LOAD 12 CHUNKS / S and exact chunk bounds before descent. Load all twelve chunks and press S. A single-chunk loader is not sufficient. The blueprint's original wave numbering and completion counters remain intact; never delete state files. A worker with no remaining blocks stays in its separate flight lane.

The generated plan fills the 166 previously empty assignments in the original 57 blueprint waves before subtracting saved progress. It contains 16 eligible adjacent-strip extensions. The actual work depends on the saved progress and the first balanced wave after upgrading. Local simulation is not an in-game performance benchmark.


## Return to depot

Press D or tap **RETURN** on the host / **D DEPOT** on the pocket. The request is saved across restarts. If the Turtles are loading material, they finish the current exclusive dock transfers and park, without departing. If they are already in flight or building, they finish that material wave and return together to their individual depot parks. At the next safe park barrier the host pauses automatically. The 9/12-chunk arrival gate must still be confirmed if reached; the return request does not override chunk-loading safety. Press S to continue with the saved materials and progress. P still pauses immediately; it does not discard a pending return request.


## Start/pause synchronization

A paused or blocked worker keeps polling the host. A durable, increasing control revision accompanies host responses, so a missed START broadcast is recovered automatically and delayed PAUSE messages cannot override a newer START. Transient movement blocks, temporary GPS unavailability and temporary shared-chest offline errors retry on the affected worker after two seconds, only while the host is running. Incorrect blocks, inventory mismatches, uncertain placement results and invalid checkpoints remain blocked until an explicit start after investigation. Previous compatible workers receive a throttled start reminder while reporting PAUSED. Update the host and workers without resetting state; the pocket program is unchanged.


## CC:Tweaked 1.89.2 update compatibility

The worker release uses a compact base64 representation of the exact same
blueprint, and intentionally has no final newline so an older text-mode updater
can install it without the legacy line-ending readback failure. Future updates
use binary file reads and writes with exact length and checksum verification.
If an earlier update left a staging file, retry the same host updateworkers
command; the updater replaces only its own staging file. Keep all checkpoints.


## Expand an existing eight-worker build to twenty-five

The original 57 wave numbers, checkpoint format, shared chest, GPS network and
completed blocks remain intact. Each remaining balanced worker rectangle is
divided into smaller disjoint rectangles for the expanded fleet. The plan uses
only the chunks needed for the original work rectangles (normally 3×3, or
3×4/4×3 for adjacent work). The maximum permitted working region is 5×5 chunks;
the fleet does not deliberately fly farther just to fill that limit.

1. Pause the existing host with P and exit its program with Ctrl+T. Replace
   the host program using the existing filename, and update the eight existing
   workers while still configured as eight:

       delete luna_fleet_host.lua
       wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Host/luna_group_host.lua luna_fleet_host.lua
       luna_fleet_host updateworkers
       luna_fleet_host run

2. Use D (RETURN TO DEPOT) during a running wave. Wait until the fleet has
   parked and the host is paused at the **next LOAD**, with no open dock lease.
   If D was used during loading and the host paused at UP, resume with S and
   request D once the convoy is flying. Expansion is refused during a partial
   material load, relocation or unfinished wave. Do not delete any checkpoint
   files or manually move the eight existing workers.

3. Exit the paused host dashboard. Register seventeen distinct new computer IDs
   in park order (or eight new IDs to expand to sixteen instead):

       luna_fleet_host expand ID9 ID10 ID11 ID12 ID13 ID14 ID15 ID16 ID17 ID18 ID19 ID20 ID21 ID22 ID23 ID24 ID25
       luna_fleet_host positions
       luna_fleet_host run

   The command prints each new park coordinate. Keep a single empty block
   between neighboring depot positions. The next banks occupy X+4, X+8 and X+12
   compared to the first bank; all parks must remain in the loaded depot chunk.
   Existing positions are never rewritten.

4. Place and fuel each new Advanced Turtle with an Ender Modem exactly at its
   printed park position (one coal block provides starting fuel). Its inventory
   must be empty after refueling. On each **new** Turtle:

       wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Turtle/luna_group_worker.lua luna_group_worker.lua
       luna_group_worker setup 6945 NEW
       wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Turtle/startup.lua startup.lua
       reboot

   Only the new Turtles need this initial installation. The existing eight
   retain their program aliases and startup files. Future `updateworkers`
   calls update the entire fleet centrally.

5. Update the Pocket Computer program once (the stored pairing is unchanged):

       delete luna_remote.lua
       wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Remote/luna_group_remote.lua luna_remote.lua
       luna_remote

   Key 9 or the PAGE button switches between workers 1–8, 9–16, 17–24 and 25;
   the keys 1–8 select a worker on the current page. Press S only after all
   twenty-five are registered and visible.

### Formation and automatic alignment

The current direct-flight mode uses the original individual safe heights and
does not reform rows at turns. Existing four-wide waves that are already in
progress retain their previous phase schedule, with the direct route taking
over at the next LOAD. See the direct-flight update instructions below.

An uncertain GPS fix is retried after one second; the worker does not move on
an unreliable fix. A single GPS request can still wait up to five seconds
for replies. Other transient movement/supply errors keep their two-second
retry delay. If the error persists, check the GPS network geometry and loaded
chunks.

Automatic ALIGN is enabled by default for the expanded fleet. At the arrival
barrier, the host waits until all workers have reported recently for two
seconds, then continues without pressing S. The user must still ensure the
whole displayed region and travel route are server-loaded; the program cannot
verify or load every Minecraft chunk independently. P cancels a pending automatic
alignment. To disable automatic alignment, pause/exit the host and use
`luna_fleet_host autoalign off` (or `on` to re-enable it).

A helper with no remaining blocks stays safely at its depot park. The pure
block-placement workload is better balanced across twenty-five workers, but
physical movement limits and serial loading at the shared chest mean actual
server speed will not necessarily triple.

## Automatic GPS parking for new workers

Only new, unregistered workers can change placement during the initial paused
expansion LOAD. Run `luna_group_worker setup 6945 NEW` from within the same
loaded depot chunk, after refueling and emptying the inventory.

If a new worker is already standing on a different valid new park, the host
automatically swaps the unclaimed ID assignments. It does not move that
worker or disturb the old eight. Previously configured parks are locked.

If a new worker is physically off-grid, it waits until every other
unregistered new worker has reported its GPS position. Start NEW setup on
the remaining new workers; an accurate park can be claimed immediately.
The host reserves an unoccupied park and grants one exclusive setup-movement
lease at a time. The worker ascends to its own safe flight lane, verifies GPS
and heading, flies above its reserved park and descends. It never digs.
Ensure that the depot columns and flight lanes are unobstructed, and keep
unregistered spare Turtles outside the reserved depot spaces. A blocked move
stops safely; rerun NEW setup after clearing the obstruction. The assigned
park and relocation lease survive a server restart. No construction can
start until setup has actually completed and every registered worker is ready.

For an already-running expanded host, install the latest host program while
paused. New Turtles must use the latest worker file for this automatic setup;
existing configured workers keep their checkpoints and positions. The pocket
program does not require another update.


### Name all workers from the host

After installing the current host and worker versions, pause the fleet
and exit the host dashboard with Ctrl+T. Run:

    luna_fleet_host labelworkers

Every registered, online Turtle sets its own label to `Eclipse-Luna-ID`
(for example, `Eclipse-Luna-6944`). The host verifies acknowledgements
and reports any offline or failed workers. Retry the command after those
workers are loaded. The command replaces existing labels, but does not
change any construction checkpoints, items, or park positions.
Resume with `luna_fleet_host run` and S.


## Four parallel loading docks (optional upgrade)

Existing single-dock installations continue to work until four-dock mode is
configured. All four chests (the existing one and three additional independent
Crystal Chests) must be connected to the same host's wired inventory network.
For the current depot (origin 2150 160 6200, existing dock chest at
2146 160 6200, compact park rows at Z6192/6194/6196/6198), install:

| Dock | Chest X Y Z | Turtle loading position X Y Z |
| --- | --- | --- |
| 1 | 2146 160 6200 | 2146 161 6200 |
| 2 | 2145 160 6200 | 2145 161 6200 |
| 3 | 2144 160 6200 | 2144 161 6200 |
| 4 | 2143 160 6200 | 2143 161 6200 |

Keep both depot chunks loaded; the fourth chest crosses the X chunk boundary.
Leave the park columns, odd-X access lanes, area between parks and chests,
and all vertical dock columns clear. Each park row has its own dock, approach
height and odd-X corridor, so four turtles can load at the same time. The
first row has seven workers in the 25-worker layout; the others have six.
Host inventory transfers are still processed safely in sequence. Returns and
fuel use the same designated chest; free dock storage slots are reusable.
Never manually put items in staging slots 1–16 during active loading.

1. With the existing host running, press D (RETURN) while the fleet is in flight
   or constructing. Wait until everyone has returned, host is paused at the
   **next LOAD** and no lease is open. If D stops at UP after a LOAD, resume and
   request D after departure. Do not interrupt a half-loaded manifest.
2. Exit the host program (Ctrl+T) and replace the host file with the latest
   Group/Host/luna_group_host.lua under its existing filename.
3. Run `luna_fleet_host updateworkers` and wait for every worker to acknowledge
   and restart. Keep all state files and existing startup scripts.
4. On the host, use `peripherals` to identify the three new chest peripherals;
   match the exact physical westward order above. Then run:

       luna_fleet_host docks CHEST2 CHEST3 CHEST4

   The original configured chest is retained automatically. For the example
   chest names minecraft:ironchest_crystal_772 through _774:

       luna_fleet_host docks minecraft:ironchest_crystal_772 minecraft:ironchest_crystal_773 minecraft:ironchest_crystal_774

   Verify with `luna_fleet_host docks`; it lists all four loading positions
   and mapped inventories. Configuration rejects a partially committed wave,
   a missing/non-inventory chest, duplicate names, or an incompatible parking
   layout. The three names MUST match the physical positions; the host cannot
   independently identify a wired inventory's world coordinates.
5. Run `luna_fleet_host run` and press S to resume. The host display shows
   active dock IDs. Old pocket remote remains compatible and can start, pause
   and request return without an update.

Each chest has a separate durable lease and exact material manifest, including
partial pickup recovery. A restart preserves all four assignments and resumes
without resetting construction progress. If a paused worker needs the existing
recover command, it must be directly above its own assigned chest. Do not empty
any chest or delete the checkpoints. Park height changes are disabled in
four-dock mode to preserve the verified access geometry.


## Direct flight route (current default)

The four-wide cruise arrangement has been retired because reforming at every
turn adds unnecessary travel time. Workers retain their individual safe flight
heights (Y227–251 for the 25-worker installation at origin Y160) and change
horizontal travel direction without forming new rows. Artificial four-block
departure spacing is also removed. Eight-block synchronized travel barriers,
disjoint build areas, four loading docks, parking and all saved progress stay
in place.

This is a **host-only update**. Pause with P, exit with Ctrl+T, replace the host
file under its existing name, then run the host and resume with S. Existing
workers and pocket remote do not need updating if they already run the
four-dock release. If a four-wide flight/build wave has started, it finishes
using its saved schedule; the next LOAD switches automatically to direct
flight. If the upgrade occurs during LOAD, the current wave may switch
immediately because its loading manifests are unchanged. Never delete
checkpoints or downgrade an already-started wave's schedule.

## Eight loading docks + FastPipeline

This upgrade extends the existing four-dock depot without moving the original
chests or parking spots. All eight independent Crystal Chests use the same
wired inventory network; the two existing depot chunks must stay loaded.

| Dock | Chest X Y Z (example depot) |
| --- | --- |
| 1 | 2146 160 6200 |
| 2 | 2145 160 6200 |
| 3 | 2144 160 6200 |
| 4 | 2143 160 6200 |
| 5 | 2147 160 6200 |
| 6 | 2148 160 6200 |
| 7 | 2149 160 6200 |
| 8 | 2150 160 6200 |

The new access routes divide each park row into two groups: three workers on
the west side use docks 1–4, and three or four on the east use docks 5–8.
Approach altitudes differ per dock (Y168–175 for the Y166 parks). The outer
odd-X corridors (X2145 and X2159) and the shared Z6199 approach boundary
must remain clear, as must every park and dock column. This keeps vertical
movement out of the other group's horizontal path.

1. Press D while constructing or traveling and wait until all workers are
   parked at the paused **next LOAD**, with no partially committed manifest.
2. Exit the host program, install the latest host under its existing filename,
   and run `luna_fleet_host updateworkers`. Wait for all 25 acknowledgements
   and worker restarts. Keep the saved states and startup programs.
3. On the host, register the additional chests in **eastward** order (X2147,
   2148, 2149, 2150). Example:

       luna_fleet_host adddocks minecraft:ironchest_crystal_775 minecraft:ironchest_crystal_776 minecraft:ironchest_crystal_777 minecraft:ironchest_crystal_778

   Verify with `luna_fleet_host docks`. The original four names are retained.
   This command refuses duplicate or unavailable inventories and partial LOAD
   states. The operator must match names to physical coordinates.
4. Run `luna_fleet_host run` and press S. The pocket remote can stay unchanged.
   Direct flight remains enabled.

FastPipeline is enabled automatically with eight docks. An empty worker saves
its exact material and conservative fuel manifest before departing the park,
and sends a preloading request. The host can stage the batch while the worker
flies to its reserved chest. Nonempty workers first return their remaining
cargo, then load normally. A lost preload message falls back to the normal
supply request on arrival. The host remembers the last successful resource
inventory for each item and rechecks its actual contents before using it again;
if it has run out, the full registered inventory network is searched.

Each chest keeps a separate durable lease and manifest. Physical pickup
counts are checked, including after a restart. Another worker cannot use an
active chest's staged or returned items, and uncertain preloading transfers
stop for manual recovery instead of blindly repeating. Inventory transfers
are serialized by the host; physical loading and travel can overlap for eight
workers. Do not edit the chest contents or saved state files while loading.

## 64-worker fleet and sixteen loading docks (latest)

This is a non-destructive expansion of the existing 25-worker/eight-dock
installation. Existing worker IDs, completed block counters, original
blueprint, source inventories, remote pairing and park assignments remain.
The fleet grows at the next fully parked LOAD boundary, not mid-wave.

**Depot:** retain chests 1–8 at their previous coordinates. Add chests 9–16
in eastward order at X2151 through X2158, Y160, Z6200; each must expose its
own wired inventory peripheral. Both depot chunks (X133–134, Z387) must
remain loaded, including the GPS network. The complete parking grid consists
of sixteen even X columns (2128, 2130, ..., 2158), four even Z rows
(6192, 6194, 6196, 6198), all at Y166. Keep the existing 25 parks unchanged;
place the 39 new Turtles in the unused grid positions. Leave every vertical
park column, every odd-X aisle, Z6199, all chest access columns and the
approach bands at Y168–183 clear. Only one Turtle uses each dock at a time,
but sixteen independent leases can load concurrently. FastPipeline stages
each manifest while that empty worker flies to its assigned chest.

1. Press D during construction/flight and wait for every old worker to park
   at the paused **next LOAD**. Do not clear the inventories or delete state
   files. If D stopped the current LOAD at UP, resume S then request D
   during flight to reach the next LOAD.
2. On the host, exit with Ctrl+T. Replace the host file and update the
   existing 25 workers remotely:

       delete luna_fleet_host.lua
       wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Host/luna_group_host.lua luna_fleet_host.lua
       luna_fleet_host updateworkers

   Wait for 25 successful INSTALLED/ALREADY acknowledgements and reboots.
3. At the host shell, configure eight additional chest names in physical
   order from X2151 to X2158 (example for Filipp's depot):

       luna_fleet_host adddocks16 minecraft:ironchest_crystal_779 minecraft:ironchest_crystal_780 minecraft:ironchest_crystal_781 minecraft:ironchest_crystal_782 minecraft:ironchest_crystal_783 minecraft:ironchest_crystal_784 minecraft:ironchest_crystal_785 minecraft:ironchest_crystal_786

       luna_fleet_host docks

4. Register the 39 new IDs using their inclusive range or all 39 individual
   IDs. Do not include an already registered ID, the host or the pocket.

       luna_fleet_host expand64 6972 7010
       luna_fleet_host positions
       luna_fleet_host run

   Keep the host paused during setup.
5. On each NEW Turtle only, insert one coal block into any slot (the installer refuels it), and
   execute this one-command bootstrap:

       wget run https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Turtle/install.lua 6945

   It downloads the worker, labels it with its own ID, registers the GPS
   position, installs startup.lua and reboots automatically after confirmed
   setup. A brand-new Turtle cannot receive wireless commands before it has
   a running listener. Correctly parked new workers are automatically
   assigned their actual free spots; if a worker is off-grid, leave it
   running while starting the other new workers. One setup relocation at
   a time is permitted. If an obstruction or fuel error occurs, fix it and
   rerun the installer. Existing state files are not reset.
6. Verify all 64 workers are online and ready, then press S. The existing
   Pocket remote automatically supports eight pages; 9 changes pages.

The original 57 waves and 5×5 maximum work-region bound are retained.
The allocation is split into up to 64 disjoint rectangles per wave. Sparse
waves may have fewer than 64 useful tasks. The direct convoy uses distinct
X-axis heights for park columns and Z-axis heights for park rows, with
eight-block synchronization barriers. At the build site, four groups of
sixteen align from Y254 into individual lanes below the holding plane
and descend into separate work rectangles; all nonempty workers then
build together. The reverse sequence brings everyone back to the existing
parks. This respects the Y255 height limit; assigning 64 individually
stacked vertical lanes above the structure would exceed it.

The host and worker checkpoints remain durable. Dock supply and recovery
follow the same exact-count rules as eight-dock mode. The in-game operator
must keep the full displayed work area and current flight route loaded;
the automatic alignment gate verifies worker communication, not chunk
loading. Do not delete checkpoints or downgrade the allocation after
expanding. Benchmark actual speed on your server: sixteen leases can
overlap physical loading, but the host still serializes wired transfers.

### Expanded setup area (64-worker fleet)

New workers can initially be positioned anywhere in the 5×5 chunk window
centered on the original park chunk (here X132–136, Z385–389).
The actual relocation route and the two final parking chunks must be loaded.
This changes only setup acceptance: the existing 64 parks, 16 docks, and
construction bounds remain unchanged. After the host-only update, rerun the
one-command installer on each NEW worker whose setup was previously rejected.
Leave waiting workers running until all unconfigured workers have reported.
The host assigns one relocation lease at a time; it does not dig obstacles.
Already configured workers need no changes.

### Parallel alignment for the 64-worker convoy

The four sequential groups of sixteen previously took turns occupying the
alignment lanes and descending. This update replaces those four cohorts
with one simultaneous approach and one simultaneous descent. The 64-worker
flight planner colors intersecting horizontal routes with different safe
heights. A barrier separates the X and Z alignment legs; paths at the same
height are disjoint during each leg. Each worker then makes a short move
within its own exclusive construction rectangle before the common DOWN
barrier. Return follows the reverse route, also in parallel. In the
published blueprint all 57 waves fit between Y225 and Y244; the old
Y254 holding movement is no longer needed. Empty assignments remain idle
at the depot. The maximum 5×5 chunk boundary, 16 loading docks, material
manifests, progress and GPS safety checks are unchanged.

Update the host and the already configured workers using the normal
wireless `updateworkers` command. The Pocket remote is unchanged.
For the earliest safe changeover, return all workers with D and wait at
the paused next LOAD before exiting the host. If an upgrade is performed
during a started wave or partially committed load, the host preserves the
old phase schedule through that wave and activates parallel alignment
only at the next LOAD. Never delete or reset checkpoints. All 57 route
plans were checked for same-height intersections; actual server speed
depends on chunk loading, wireless latency and Turtle movement time.


### Automatic depot position correction

At the next safe parked LOAD boundary and before departure after loading,
the host automatically verifies each of the 64 workers' actual GPS
position against its existing assigned park. Correct workers wait at
their parks; a misplaced worker receives an exclusive correction lease,
uses the clear depot airspace above the loading lanes, and confirms
arrival. The host remains running and resumes normal loading or departure
without another START. No checkpoints, cargo, recipes, park assignments,
or construction progress are reset. The audit and correction lease survive
restarts. An unexpected GPS fix is checked twice before movement. Keep
the depot and GPS hosts loaded and routes clear; the worker never digs.
If an assigned park is occupied or GPS cannot be confirmed, the group
waits rather than risking a collision. Pause prevents movement as usual.
The automatic audit begins at the next safe boundary, not during an
already-committed flight, build or material transfer. Existing dock routes
also recover from an incorrect dock column via the assigned approach lane.

Update the host and all workers with the normal wireless `updateworkers`
command. The Pocket remote does not need updating.


### Continuous convoy cruise and separate loading lanes (latest)

At the next safe LOAD boundary, the former eight-block barriers on each
straight 64-worker cruise leg are merged into one leg. Individual workers
receive permission to move no more than ten blocks ahead of the slowest
worker's confirmed travel progress (relative to its own formation slot).
Missing or stale reports are conservative; a stopped worker cannot be left
behind. Workers continue without a whole-fleet stop every eight blocks.
The actual lane geometry is unchanged. At turns, alignment, descent,
building and arrival, the original strict barriers remain. The route and
progress floor are saved across restarts.

Each of the sixteen dock slots now has two distinct heights: outgoing
(return) Y168, 170, ... 198, with its incoming lane one block higher
(Y169, 171, ... 199 at the current Y166 depot). Other slots never share a
lane height. Keep all of this depot airspace clear and loaded. A worker
secures a dedicated return-lane lease before leaving a chest, verifies
that it has cleared the chest column, and immediately releases the chest
for the next worker. The outgoing worker continues on its lower lane.
The new incoming worker approaches on its upper lane and can load while
the previous worker returns. It waits at the chest if the lower return
lane is still occupied. Both leases survive a restart and are released
only after GPS-confirmed safe handoff/arrival. The 16 parallel docks and
FastPipeline manifest prefetch are preserved.

Install the normal host/worker update once. Existing partially completed
waves and dock trips finish under the old schedule; the new schedule
activates automatically at the next safe LOAD. The Pocket remote, park
assignments, saved inventory manifests and construction progress stay
unchanged.

### Full-load 5×5 construction windows

For an existing 64-worker build, the host finishes the currently committed
legacy wave and automatically switches the remaining work into actual
5×5-chunk (80×80-block) windows. Each window is partitioned into up to 64
disjoint work rectangles, including the remaining blocks from the old
neighboring regions. The planner fits each exact material manifest into
15 stack slots and reserves the final slot for fuel. Exceptionally dense
windows may use multiple trips on disjoint columns. A sparse window or
partly built station may still leave free slots: only required blocks are
collected. Workers without assigned blocks and without residual cargo
stay at their verified parks, rather than flying to the dock empty.
The existing 16-dock FastPipeline, split inbound/outbound lanes, parallel
alignment and ten-block cruise tolerance are retained.

The migration cutoff and per-worker plan are saved. Old job ownership and
placed-block progress remain unchanged; only unfinished future work is
regrouped. Do not delete the state files. The host and Pocket still show
the inclusive chunk bounds; ensure all 25 chunks in the current window
and the flight route are loaded. The Pocket software need not change.
Update the host, then use its normal `updateworkers` command for all
64 workers, and resume. No new setup is required.

### Synchronized return (current default)

All assigned workers wait for the BUILD barrier, then use the existing
synchronized UPBACK, alignment, return cruise and PARK phases. The ten-block
straight-flight tolerance and all 16 loading docks remain enabled. Keep the
entire convoy's displayed construction and flight chunks server-loaded.

Install this host-only update while paused; no worker or Pocket update is
required from the previous load-meter release. An already active independent
BUILD wave must finish under its original protocol because some workers may
already be at the depot or carrying the next wave's resources. Its reserved
routes and manifests remain valid. The host records a persistent cutoff and
returns as a convoy in all following waves; if the next independent BUILD has
not started yet, the change applies immediately. Previously prepared cargo is
verified normally. Do not delete saved states or reset construction.

CC:Tweaked 1.89.2 rejects duplicate table references when serializing even
acyclic data. Return reservations now contain independent coordinate copies;
checkpoint serialization also safely normalizes shared values and rejects
actual cycles. A previously interrupted grant is saved before it is sent
again. Missing return leases are reconciled only at a worker's exact assigned
park using fresh matching GPS telemetry. If a physical location does not match
GPS, pause and verify the GPS network before resuming.

### Immediate grouped recall and staged departure

Press **D** during a grouped BUILD to stop each worker after its current
verified block. The saved per-worker cursor, placed-block count and remaining
materials are never reset. The convoy uses its existing coordinated return
lanes and stops at the depot; S resumes the same wave from each worker's next
unfinished block. Retained cargo is checked against the exact remaining
manifest and reused when there is enough fuel, or refilled normally. A worker
whose assignment is already complete stays at its own park during the resumed
wave. If D is pressed on an outgoing straight cruise, the convoy reverses at
the next synchronized endpoint; during local alignment it completes the safe
alignment barrier, skips new construction and returns. Already started dock
transfers finish safely before parking. P pauses without recalling the fleet.
The last legacy independent-return BUILD is not reinterpreted: allow that
wave to finish its remaining returns/refills before the grouped recall applies.

On the next untouched grouped LOAD, each worker with a nonempty assignment
or remaining work verifies its own park and completed dock release, then gets
a staging grant in its own vertical park column. Grants are spaced 1.5 seconds
apart; workers climb concurrently on separate columns and wait at their
assigned X-cruise altitude. The next group movement cannot start until every
worker has confirmed its staged altitude or its idle park. D during staging
finishes actual pickup transfers, brings every staged worker back down and
pauses at the same job. Park, route and material checkpoints survive restarts.

If a lower worker from the old broken independent-return wave is on a dock
but no longer owns its manifest, the host may reserve a lower evacuation lane
only from the verified dock position. The orphan brings its retained cargo
back to its own park and rejoins the loading queue without touching someone
else's chest. An inbound worker encountering a blocked dock column backs out
at its own upper approach altitude and waits while the outbound worker leaves.
No digging or arbitrary movement is used. A one-block drift at a legacy
return's start is corrected only into the worker's own exclusive rectangle.

**Update the host and all workers** through `luna_fleet_host updateworkers`
while paused. The Pocket protocol and pairing remain compatible; staged
workers show STAGED in the existing overview. Wait for every worker to report
INSTALLED or ALREADY, then run the host. A disconnected/unloaded worker has to
be brought back online before it can receive the central update. Never delete
checkpoint files. Keep the park columns and all flight/dock lanes clear.

### Live fleet loading progress

The host and Pocket show LOAD 37% 12/64 READY during loading and
BUILD NEXT ... only while finishing a legacy independent-return wave. The percentage
weights workers equally: each contributes its verified fraction of collected
building material; fuel is excluded. Empty assignments contribute only when
the worker has confirmed readiness. The fleet cannot show 100% until every
worker has committed its load/refill barrier and reached its park. When the
next departure phase begins, 100% CHECK indicates the GPS park audit;
GO indicates the departure gate has cleared. Pause and chunk-loading
requirements still apply. The UI does not control movement or alter manifests.
The Pocket also shows aggregate cargo block counts when all manifests have
reported, and individual cargo counts in worker details.
The Pocket remote from the earlier load-meter release remains compatible. If
it has not yet been installed, update it once to see the percentage display;
its saved pairing is preserved.

### Depot obstacle recovery

The 64-worker fleet keeps its original long-distance flight routes. A blocked
dock departure can use the rear of its assigned chest column, and a blocked
parking descent can search the immediate side aisle. A legacy worker stranded
near the depot without its own valid dock admission may receive an exclusive
low-depot evacuation grant, retaining cargo until it reaches its assigned
park. Other workers' dock reservations and staged materials remain intact.
The detours use bounded, physically checked movement only: no mining, no
attacking, no resetting progress. If no free route is available, the worker
waits and retries rather than forcing its way through. GPS, fuel and loaded
chunks are still required. Update host and workers; the Pocket is unchanged.

**Straight-route refinement:** ordinary clear depot routes keep their direct
movement. After a real obstruction, the worker plans a short alternative
in memory instead of physically exploring and backtracking. If the pickup
or parking cell is occupied, it waits at the adjacent free cell and retries
after five seconds. The detour checkpoint survives interruption; restarting
the worker is not needed to retry. Once verified, the worker continues
normally. No changes to the host routes, depot assignments or Pocket.

### Reserved rear dock exit and handoff recovery

The 16-dock lower return lane now allows either the original front exit
or the rear exit on its assigned chest X and return height. The rear is
used only when the direct front exit is obstructed, or to continue a
verified interrupted detour. The host checks the worker's own return-lane
reservation and fresh GPS before releasing the rear exit, then waits for
the normal exact-park acknowledgement. A legacy HANDOFF checkpoint that
no longer matches the physical position requests a verified repair; an
unrelated or distant GPS position is not moved automatically. No foreign
dock lease or staged materials are released. If both exits are occupied,
the worker waits without moving. Update both host and workers; remote
and all saved progress remain unchanged.

### Restart-safe GPS heading calibration

Each heading probe records its exact original GPS position before the
test movement. If reversing that single movement is blocked, the worker
waits and retries the reverse after one second instead of repeatedly
probing from a shifted position. A restart during the test resumes the
same checkpoint. An uncertain GPS reading never invents a direction;
the original position is verified before construction or flight resumes.
Ordinary blocked movement retains an already known heading when GPS
confirms the precise reported position. Only workers need this update.
For workers already displaced by the older bug, a single horizontal block
outside a legacy reserved independent return leg can be corrected back
inside that leg's existing safety margin at its validated height. Larger
deviations still require inspection.

### Final legacy-wave loaded recovery

If a worker has the exact next-wave material manifest already on board,
its own saved park can be reconciled with missing legacy load/return
acknowledgements. The final three or fewer uncommitted workers may request
an exclusive compact-depot return once all unfinished workers have fresh
GPS reports inside the depot and no independent-flight lease remains.
One worker at a time flies at its recorded altitude to its assigned park;
the verified cargo is retained. The host checks any owned staging chest
is empty and never clears another worker's leases or cargo. No build cursor
or wave acknowledgement is reset. A paused or restarted recovery resumes
the durable grant. Low fuel is checked again before the next departure.
Update both host and workers; remote is unchanged.
