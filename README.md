# Eclipse Luna Builder

Autonomous construction of a floating lunar casino station for **Tekkit SMP 1.0.5 / Minecraft 1.12.2 / CC:Tweaked 1.89.2** with Plethora inventory peripherals. The current fleet supports 64 building Turtles, 16 loading chests and work regions of up to 5 x 5 chunks. The station is 226 x 226 x 64 blocks, with five domes, two casino floors and space for concealed cables.

![Eclipse Luna exterior](preview/Eclipse-Luna-Exterior.jpg)

## 1. Which files do I need?

| Device | Repository file | Name inside ComputerCraft |
| --- | --- | --- |
| Construction host | [Host program](Group/Host/luna_group_host.lua) | `luna_fleet_host.lua` |
| New building Turtle | [Worker installer](Group/Turtle/install.lua) | Run once; installs worker and startup |
| Building Turtle | [Worker program](Group/Turtle/luna_group_worker.lua) | `luna_group_worker.lua` (older eight: `luna_fleet_worker.lua`) |
| Construction host | [Automatic startup](Group/Host/startup.lua) | `startup.lua` (optional) |
| Building Turtle | [Automatic startup](Group/Turtle/startup.lua) | `startup.lua` (installer creates it) |
| Ender Pocket Computer | [Remote control](Group/Remote/luna_group_remote.lua) | `luna_remote.lua` (optional) |

**For an existing, configured fleet, you only update the host manually.** The host downloads the current worker program and updates every registered, reachable Turtle with `luna_fleet_host updateworkers`. The worker file must remain in this repository because the updater and installer download it. The material list, schematic and preview are for planning only; the Lua worker already contains the blueprint.

## 2. Record your own computer IDs before setup

Run `id` at the ComputerCraft shell of each device and write down its actual computer ID. Do not copy someone else's IDs.

- **Host ID**: the separate Advanced Computer controlling construction (example: `6945`).
- **Worker IDs**: every building Turtle, exactly once. For the 64-worker expansion this is the original 8 + 17 + 39 additional distinct IDs. Record all of them, including gaps in numbering.
- **Pocket ID**: the Advanced Ender Pocket Computer, if using the remote (example: `6953`).
- **GPS host IDs**: optionally record them for maintenance; GPS setup uses the four hosts' actual X Y Z coordinates, not their IDs in the fleet list.

Never include the host, Pocket, GPS hosts or non-building computers in the worker list. Wired chest peripheral names (for example `minecraft:ironchest_crystal_771`) are separate from computer IDs. Use `peripherals` to list them and match each name to its actual physical chest.

## 3. Existing fleet: install or update the host

If setup is already complete, **do not run setup again**. Keep the saved progress, configuration, inventory and remote pairing.

1. On the host, request RETURN (`D`) if a safe parked update is possible, wait for the fleet at a paused barrier, then use `P` and `Ctrl+T` to exit to the shell. If the startup loop restarts the dashboard, stop it as well. Check `id` to make sure this is the host, not a Turtle.
2. Download the latest host to a temporary name, then replace only the old program after the download succeeds:

```text
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Host/luna_group_host.lua luna_host_new.lua
delete luna_fleet_host.lua
move luna_host_new.lua luna_fleet_host.lua
```

3. Update all registered workers from the host:

```text
luna_fleet_host updateworkers
```

`INSTALLED` means a worker updated and reboots; `ALREADY` means it is current. Resolve any `OFFLINE` or `ERROR` entries before resuming the fleet. Retry when workers are loaded and running. Ender modems cannot switch on a powered-off Turtle; a brand-new Turtle needs the installer once. The updater preserves checkpoints and recognizes both established worker filenames.

4. Start the dashboard:

```text
luna_fleet_host run
```

Press **S** when all workers are ready and the relevant chunks are loaded. On an existing host, leave its working startup script unchanged. For the filename `luna_fleet_host.lua`, the optional host startup file in the table runs the dashboard automatically after reboot.

## 4. Setup and expansion (first registration only)

**Important:** this Group edition was originally developed as a migration from a SingleDock/Fleet build. Its current setup imports the original eight-worker configuration and the exact 526-block starting prefix. It is not a blank-world, one-command installer. An existing Group installation skips the legacy setup below entirely. The older setup scripts remain available in [the archived release](https://github.com/Aziankevvv/Eclipse-Luna-Builder/tree/c4f86c43b4f8406c8cca32defa94a5f3bfe4544b) without cluttering the current branch. Keep any existing state files.

### 4.1 Requirements and legacy first registration

- One dedicated Advanced Computer, Advanced Turtles with Ender Modems, four loaded GPS hosts with correct XYZ coordinates ([GPS guide](https://tweaked.cc/guide/gps_setup.html)), wired inventory modems and fuel. Keep the storage, host, GPS hosts, travel routes and active building chunks server-loaded.
- The current saved-plan geometry was developed for origin `2150 160 6200` (X Y Z); the generated plan requires X mod 16 = 6, Z mod 16 = 8, enough vertical clearance and compatible depot geometry. Do not assume arbitrary coordinates or a different existing prefix work. Use the example geometry for the 64-worker setup; the construction spans X2150..2375, Y160..223, Z6200..6425.
- Follow the archived [SingleDock setup](https://github.com/Aziankevvv/Eclipse-Luna-Builder/blob/c4f86c43b4f8406c8cca32defa94a5f3bfe4544b/SingleDock/README.md) to configure the original dock and material sources, and the archived [Fleet setup](https://github.com/Aziankevvv/Eclipse-Luna-Builder/blob/c4f86c43b4f8406c8cca32defa94a5f3bfe4544b/Fleet/README.md) for the eight-worker migration. In their older `wget` commands substitute `c4f86c43b4f8406c8cca32defa94a5f3bfe4544b` for `main` to download historical files. The Group importer requires the previous SingleDock build to have stopped at exactly 526 blocks; do not substitute a different number or fabricate a checkpoint.
- In the **legacy Fleet host**, register your exact original eight distinct Turtle IDs, replacing the placeholders with your real numbers (not the Host or Pocket ID):

```text
luna_fleet_host setup 526 ID1 ID2 ID3 ID4 ID5 ID6 ID7 ID8
luna_fleet_host positions
```

Complete the archived Fleet registration at the compact park positions. When all eight have been gathered and paused, follow the archived [Group migration instructions](https://github.com/Aziankevvv/Eclipse-Luna-Builder/blob/c4f86c43b4f8406c8cca32defa94a5f3bfe4544b/Group/README.md#1-prepare-the-existing-fleet) using the current Group host and worker files from section 1. The Group host setup command is `luna_fleet_host setup GATHERED`; it imports the IDs, origin, storage rules and saved progress from the legacy Fleet host. Do not run that command on an already configured Group system.

### 4.2 Register all remaining workers

For an already configured eight-worker Group, install the current code and ensure all original workers are registered. For each expansion, all current workers must be at the paused, untouched next LOAD barrier, with no pending dock transfers. Register the IDs of all new workers on the host. Commands below are templates: replace each placeholder with your own ID.

**8 to 25 workers** (17 new IDs):

```text
luna_fleet_host expand ID9 ID10 ID11 ID12 ID13 ID14 ID15 ID16 ID17 ID18 ID19 ID20 ID21 ID22 ID23 ID24 ID25
luna_fleet_host positions
luna_fleet_host run
```

During setup keep the host paused. Place every new Turtle at its listed position and perform section 4.4. The original eight parks must match the compact grid. For the final sixteen-dock layout, the initial eight park anchor must be `2146 166 6192`. If the older fleet is parked higher, use `luna_fleet_host parkheight 166` before installing multiple docks; it relocates at a safe barrier. Verify the actual positions rather than guessing.

### 4.3 Connect all 16 loading chests and expand from 25 to 64

For the example layout, place Crystal Chests side by side along Z6200, Y160. The original dock is X2146; docks 2-4 go west to X2145, X2144, X2143. Docks 5-16 go east from X2147 to X2158. Each must have its own active wired inventory modem and be connected to the host. Keep all park columns, odd-X aisles, Z6199, rear Z6201-6202 and Y168-199 docking lanes unobstructed. Park columns: even X2128..2158, Z6192/6194/6196/6198, Y166. Use the coordinates reported by the host for actual individual IDs.

At the appropriate paused LOAD boundary, configure the three, four, and eight additional chests in physical order (skip stages that are already configured):

```text
luna_fleet_host docks CHEST2 CHEST3 CHEST4
luna_fleet_host adddocks CHEST5 CHEST6 CHEST7 CHEST8
luna_fleet_host adddocks16 CHEST9 CHEST10 CHEST11 CHEST12 CHEST13 CHEST14 CHEST15 CHEST16
luna_fleet_host docks
```

Replace `CHEST2` etc. with actual peripheral names. All 16 docks must be configured before expanding the 25-worker fleet to 64 workers.

Register the **39 new Turtle IDs** using `luna_fleet_host expand64` followed by all 39 individual IDs, separated by spaces. If and only if all 39 IDs are consecutive, use their inclusive range instead:

```text
luna_fleet_host expand64 6972 7010
luna_fleet_host positions
luna_fleet_host run
```

The numbers above are an example, not defaults. Do not repeat IDs already registered. Keep the host paused; its existing 25 assignments are preserved.

### 4.4 Install each NEW worker once

On each unconfigured additional Turtle (not the host), fit an Ender Modem, insert one coal block in its inventory for starting fuel, and run the installer with your own host computer ID. Example:

```text
wget run https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Turtle/install.lua 6945
```

The installer downloads the current worker, labels it `Eclipse-Luna-ID`, registers it using GPS, installs startup and reboots after confirmed setup. Leave a worker waiting for setup relocation running while registering the others. If setup is rejected, fix the indicated problem and retry. Never rerun NEW setup for a configured worker. Future updates go through `luna_fleet_host updateworkers`, not 64 separate downloads.

Check that every registered worker is online and ready before pressing S. Use `luna_fleet_host positions` to check the assignment list.

## 5. Optional Pocket remote

On the paused host shell, pair your actual Pocket Computer ID, not the example ID:

```text
luna_fleet_host remote 6953
luna_fleet_host run
```

On the Advanced Ender Pocket Computer, download the remote and enter your actual Host ID and the private code displayed by the host:

```text
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Remote/luna_group_remote.lua luna_remote.lua
luna_remote setup 6945 YOUR_PAIR_CODE
luna_remote
```

For an already paired Pocket, replace only `luna_remote.lua` if needed and run it; pairing is retained. The local pairing limits access but Rednet is not encrypted. Do not share the code.

## 6. Controls and operation

| Host command / key | Function |
| --- | --- |
| `luna_fleet_host run` | Open live dashboard |
| `luna_fleet_host updateworkers` | Update registered reachable workers centrally while paused |
| `luna_fleet_host positions` | Show worker IDs and assigned park coordinates |
| `luna_fleet_host docks` | Show dock inventory names and coordinates |
| `luna_fleet_host status` | Show saved configuration and progress |
| `luna_fleet_host labelworkers` | Label all reachable workers by ID |
| `luna_fleet_host autoalign on` / `off` | Enable/disable automatic alignment while paused |
| S / P | Start or resume / pause |
| D | Request return to depot and checkpoint progress |
| 1-8 / 9 | Select a worker / change page |

The latest system loads exact needed materials into independent docks, pre-stages supplies while empty workers approach, tracks loading percentage and worker readiness, then coordinates flight and construction inside the displayed region. Completed workers return together in current grouped waves; a still-running historical independent-return wave must finish under its original protocol. Automatic alignment requires all workers to report recently; it does not load chunks itself. A blocked route retries or takes a bounded depot detour when possible. Workers never automatically dig existing structure. Staging slots 1-16 must not be changed manually during loading.

**Restart safety:** never delete `luna_*_state.a` or `.b` files, overwrite a pending dock manifest, or downgrade programs during construction. Keep the loaded path and all GPS hosts available. Use pause and verified park positions before updating. Local simulation tests are not a guarantee of live server performance.

## 7. Blueprint and planning files (optional)

- [Material counts](Eclipse-Luna-Materialliste.csv): 135,248 planned blocks, including 6,360 sea lanterns.
- [Schematica blueprint](Eclipse-Luna-Orbital.schematic): optional Minecraft 1.12.2 schematic; not required by the Lua programs.
- [Historical releases and detailed migration notes](https://github.com/Aziankevvv/Eclipse-Luna-Builder/tree/c4f86c43b4f8406c8cca32defa94a5f3bfe4544b): original versions remain in Git history, not in the active file tree.
