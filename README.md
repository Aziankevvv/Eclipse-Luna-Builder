# Eclipse Luna Builder

A floating lunar station blueprint and autonomous building system for **Tekkit SMP 1.0.5 / Minecraft 1.12.2 / CC:Tweaked 1.89.2**. The structure is static; it does not physically fly.

![Station exterior](preview/Eclipse-Luna-Exterior.jpg)

## Features

- 226 × 226 footprint, 64 blocks high; 135,248 blocks and 6,360 sea lanterns.
- Five domes: central 70-block casino, four 56-block wings, enclosed radial corridors and outer ring.
- Three-block floor/ceiling sandwich conceals cable routing.
- One construction host and one moving Turtle, with 16 dedicated material supply chests and one fuel chest.
- GPS-calibrated restart, two alternating checksummed checkpoints, live progress, pause/resume.
- Stops on unexpected blocks, missing stock or blocked movement; never automatically digs.
- Includes a legacy Schematica schematic and exact material counts.

## Recommended: single Crystal Chest

Use the [Single Chest edition](SingleDock/README.md) with one shared pickup, fuel and return dock. It supplies the Turtle from registered wired resources and Energy Condensers. The [three-chest Network edition](Network/README.md) and original 16-chest edition below remain available.

## Fleet upgrade

Use the [Fleet edition](Fleet/README.md) to migrate a docked SingleDock build to 2–8 construction Turtles with a shared Crystal Chest and preserved progress.

## 3×3 chunk group upgrade

Use the [Group Convoy edition](Group/README.md) to migrate the eight-worker Fleet to synchronized loading, travel and construction within a single nine-chunk region.

## Installation

Use a **new dedicated host and Turtle**, not your existing storage/autocrafting computer. Ender modems are recommended for both. Four continuously loaded GPS hosts must already be configured in the same dimension. For GPS instructions, see [CC:Tweaked's GPS guide](https://tweaked.cc/guide/gps_setup.html).

On the construction host:

```text
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Host/luna_host.lua luna_host.lua
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Host/startup.lua startup.lua
```

On the moving Turtle:

```text
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Turtle/luna_worker.lua luna_worker.lua
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Turtle/startup.lua startup.lua
```

The Turtle script already contains the full blueprint. No external bridge or Python installation is needed. The schematic is a separate preview/build-planning artifact; do not download it into the Turtle.

## Setup

1. Choose an empty build volume. The lower northwest origin is `X Y Z`; the station occupies `X..X+225`, `Y..Y+63`, `Z..Z+225`. Keep the west service corridor clear. Origin Y must be 1–190.
2. Place the 16 material chests at `X-4, Y, Z+0/2/.../30`, plus the fuel chest at `X-4, Y, Z+32`. Stock each with only its assigned material. See [stock positions](Lager-Positionen.txt) and [material quantities](Eclipse-Luna-Materialliste.csv). Large bulk stores may supply these chests via pipes/hoppers.
3. Put the Turtle directly above the fuel chest at `X-4, Y+1, Z+32`. Refuel it if necessary and empty its inventory. Run `gps locate` and verify its actual coordinates.
4. Run `id` on both computers and record their real IDs.
5. On the host, run `luna_host setup TURTLE_ID`. On the Turtle, run `luna_worker setup X Y Z HOST_ID`, using your actual origin and host computer ID.
6. Reboot both. On the host dashboard press **S** to start/resume, **P** to pause, or **R** to refresh. An advanced monitor is optional.

The German [step-by-step guide](README-DE.txt) covers the exact GPS, stock, and restart setup in detail. Never delete the worker checkpoint files during construction.

## Important limits

The host, GPS constellation, material stores and Turtle's current/next chunks must be loaded. GPS is not a chunk loader. Build permissions, material transfers, Galacticraft air sealing and oxygen supply must be verified on your server. The station does not include operating casino games or life-support machinery.

The complete 135,248-block blueprint and interrupted-placement/restart behavior were validated in a local simulation, not on a live Tekkit SMP server. Start with a supervised test. If a server rolls the Minecraft world and the computer filesystem back to different points, check them manually before resuming.
