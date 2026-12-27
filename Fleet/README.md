# Eclipse Luna Fleet: 2–8 construction Turtles

**Upgrade from the SingleDock edition without rebuilding the completed portion.** All workers share the same Crystal Chest, Energy Condensers and inventory network. The host gives exactly one Turtle exclusive access to both the overhead flight corridor and the dock. The other Turtles independently construct balanced, disjoint X sectors, bottom-up, without digging. Work is divided by actual block count, not equal distance.

## 1. Safely finish the old single-Turtle session

1. On the old host dashboard press P. Wait for PAUSED, and note the progress. Do not remove the Turtle or delete state files.
2. On the old Turtle stop its automatic program with Ctrl+T until the shell prompt appears. Update **only** the old program to the [latest SingleDock worker](../SingleDock/Turtle/luna_worker.lua). Keep its checkpoint files. Run:

```text
luna_worker dock
```

3. Keep the old host dashboard running during the return. When the old host shows **DOCKED**, note the exact block count. The old worker returns its inventory and retains the cursor. Stop the old host and worker, including their old startup loops. Never run both editions against the same chest.

## 2. Install and register the fleet

Use 2 to 8 normal or Advanced Turtles, each equipped with an Ender Modem. The original host and inventory network are reused, and all registered condensers are imported. Keep the dock's west flight column and overhead plane clear. The origin Y must leave at least 66 blocks of height.

On host:

```text
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Fleet/Host/luna_fleet_host.lua luna_fleet_host.lua
```

Use the exact original DOCKED block count, followed by every fleet Turtle computer ID. For example, with eight workers:

```text
luna_fleet_host setup 526 ID1 ID2 ID3 ID4 ID5 ID6 ID7 ID8
luna_fleet_host positions
```

The program rejects migration unless the old host's saved report says DOCKED with that exact count.

### Optional: compact parks near a chunk loader

Before any fleet worker begins a transit or construction, place all parking positions in a compact 2×4 grid with two-block spacing. The following anchor is suitable for the example loader at 2150 223 6198 and puts all eight parks inside its chunk:

```text
luna_fleet_host parkbase 2146 224 6192
luna_fleet_host positions
```

All park positions must be west of the construction volume and no park may overlap the shared dock column. Keep their upward route to the transit plane clear. If a worker was already configured in an old position but has not started building or transit, stop it, label it before moving, place it at its new position, update its program, and run `luna_fleet_worker repark 6945` instead of setup. The host refuses access to an outdated parking assignment. It automatically imports the origin, original dock location, peripheral name and source rules. The eight sectors cover the remaining blueprint, excluding the saved prefix. Their widths are automatically balanced by block count.

Place each Turtle at the exact GPS parking coordinate listed for its ID. Give each Turtle a coal block manually using `refuel 1` and empty its 16 inventory slots afterwards. Default parking coordinates are outside the build at Z = origin Z - 2, at Y = origin Y + 64. If using compact parks, follow the coordinates returned by the host instead. Leave these positions and the entire flight plane (origin Y + 66) clear. The Turtle can fly autonomously from there.

Install on **each** Turtle:

```text
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Fleet/Turtle/luna_fleet_worker.lua luna_fleet_worker.lua
```

On the original Turtle, after confirming DOCKED, you can remove the old `luna_worker.lua` program to free disk space. Do not remove its checkpoint files. Use the shared host's ID (for example 6945).

On host, run:

```text
luna_fleet_host run
```

On each Turtle, while at its park:

```text
luna_fleet_worker setup 6945
```

The host returns the assignment; the setup checks the GPS position and starting fuel. After setup, run `luna_fleet_worker auto` on each Turtle or install the corresponding startup file and reboot. Replace the old host and Turtle `startup.lua` files with the new startup files if automatic restart is desired:

```text
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Fleet/Host/startup.lua startup.lua
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Fleet/Turtle/startup.lua startup.lua
```

Use the appropriate command only on its respective device; `wget` cannot overwrite an existing file. Preserve old state files. On the dashboard S starts/resumes all, P pauses all, R requests status.

## 3. Shared docking and recovery

An exclusive, durable lease protects the entire elevated transit route and material chest. Each worker saves its own sector cursor and trip phase. The host preserves the lease across reboot and never grants another worker access until the first has completed collection, exited to its own sector/park and acknowledged release. No timed-out lease takeover is allowed. A lost release acknowledgement is idempotent. Fuel and material returns are handled through the original 108-slot chest. Coal blocks must be available as before. On completion, workers return unused material and fuel to the dock and park at their assigned coordinates.

If a worker is blocked or unloaded while holding the lease, the rest wait for the dock until it resumes. Fix the obstacle or reload the chunk; do not delete the checkpoint, forcibly release the lease, or run the old dock script. Keep the four GPS hosts, host computer, storage network and active construction/transit chunks loaded. No chunk loader is included. This safe single-dock design is not an eightfold speed guarantee; the shared transit path serializes refills.

## Validation

Local Lua simulation used the real host and worker entry points, strict legacy serialization, finite fuel, a single shared inventory and collision checks. Eight workers preserved the first 526 blocks and placed exactly 134,722 remaining blocks; the final world matched all 135,248 planned blocks. Host/worker restart during material pickup, power loss after placement, and lost release acknowledgement were exercised. Live Tekkit SMP testing remains necessary.

## Recover an interrupted pickup

If the dock is emptied or a legacy ComputerCraft pickup fetched too many matching blocks, the lease holder stops with a manifest mismatch. **Do not clear state files, manually release the lease, or restart construction blindly.** Pause all workers (P), stop their startup loops, replace the host and all worker program files with the latest release, and restart the host dashboard. The updated workers take the exact remaining count, including partial stacks from a shared chest. The host rejects outdated worker versions.

On the paused lease owner only, when it is directly above the dock and the saved trip is PICKUP or FINAL_PICKUP, run:

```text
luna_fleet_worker recover
```

The program verifies ownership, GPS, all cargo, and the saved manifest; it returns its inventory into the same chest and resets only the pending material staging phase. The construction cursor, completed blocks, fleet registration, and lease remain intact. If the chest is full, or an unknown cargo item is present, recovery stops without deleting anything. After RECOVERED, reboot the updated workers and press S to resume.

## Temporary dock disconnects

The host now waits rather than blocking on a temporary failure to read the shared dock. It never grants a new transit lease while the chest is disconnected, and it retains an existing lease until physical pickup/release verification succeeds. Reconnection alone does not replace chunk loading: the GPS hosts, wired storage network, all travelled chunks and the shared chest still need to remain loaded. Press keys 1–8 or touch a worker row on the dashboard for its latest GPS position and detailed status; 0 restores dock-owner details.
