# Network stock edition (recommended)

The station blueprint is unchanged. This optional version replaces the 16 separate material pickup chests with a single centrally supplied pickup chest, plus a return chest and a fuel chest. The host manages a dedicated wired inventory network, including compatible ProjectE Energy Condensers. The moving Turtle uses its Ender Modem; it does not need a wired modem.

## Hardware and geometry

Use three **ordinary or Iron Chests (e.g. Crystal Chest)** at the following positions, relative to the build origin X Y Z:

| Purpose | Position |
|---|---|
| Pickup | X-4, Y, Z |
| Return | X-4, Y, Z+2 |
| Fuel | X-4, Y, Z+4 |
| Turtle start | X-4, Y+1, Z+4 |

Keep the entire west service flight column clear. Keep the pickup exclusively for the construction protocol (no external pipes should add/remove from it). The return chest needs room for recovered unused blocks; the host prioritises its contents for subsequent batches. The fuel chest needs coal or coal blocks if server fuel is enabled. Automated fuel production may feed it separately.

Connect **pickup, return, and all selected resource inventories** to the host using Wired Modem Blocks and Networking Cable. Activate each modem. Attach an Ender Modem to the host as well, and equip the Turtle with an Ender Modem. The GPS constellation still needs four loaded computers in the same dimension.

### Install on fresh host and Turtle

Host:

```text
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Network/Host/luna_host.lua luna_host.lua
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Network/Host/startup.lua startup.lua
```

Turtle:

```text
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Network/Turtle/luna_worker.lua luna_worker.lua
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Network/Turtle/startup.lua startup.lua
```

These files are standalone. Do not mix the original and network versions. If you have already installed the original files on a fresh, **unstarted** build, replace those files with the matching network versions. Do not swap versions mid-build. This version uses separate persistent checkpoint files.

## Setup

1. Place the three dock chests as specified above. Pickup must be empty. Ensure the slot count is at least 15. Place the Turtle above the fuel chest.
2. On the host, run `luna_host peripherals` to see accessible inventories. Note the exact pickup and return peripheral names. Run `id` on both computers.
3. On the host: `luna_host setup TURTLE_ID PICKUP_PERIPHERAL RETURN_PERIPHERAL`. Replace placeholders with real names/ID.
4. Register storage: `luna_host addstores ALL` scans compatible chests, Binnie inventories, Black Hole inventories and ProjectE condensers on **your dedicated construction network only**. Never connect an unrelated shared storage network. For explicit sources instead, use `luna_host addstore PERIPHERAL_NAME`. List registered sources with `luna_host stores`.
5. **Energy Condenser MK2:** the supported 84-slot layout is discovered automatically and only the output slots 43–84 are used. **MK1:** register the exact output target explicitly, for example `luna_host condenser projecte:condenser_12 minecraft:concrete@7` for Gray Concrete. The 91-slot layout is supported. Set matching targets and supply EMC yourself. The host never changes condenser targets, touches the lock slot, withdraws MK2 inputs, or sends materials into a condenser. Unknown layouts are skipped. Item IDs and metadata are in [the material list](../Eclipse-Luna-Materialliste.csv).
6. Confirm GPS location and Turtle fuel; empty all its inventory slots before setup. On Turtle: `luna_worker setup X Y Z HOST_ID`, using real coordinates and host ID.
7. Reboot both devices. Host dashboard: S start/resume, P pause, R status. If the stock is temporarily empty, the Turtle waits at the pickup chest and the host retries the missing materials as they are generated. Wrong blocks/metadata or inconsistent pickup contents stop the build.

## Restart safety

The host constructs an exact batch of at most 15 stacks in known pickup slots. The worker records the requested batch before sending. The host records FILL before transferring, verifies the physical chest after each transfer, and writes READY to both checksummed checkpoint copies **before** allowing the Turtle to collect. A restart during filling resumes only the missing quantities; a restart during pickup does not refill the ready batch. The Turtle checks that inventory plus remaining pickup contents equal the requested manifest. It then verifies every placed block and records progress using the same GPS-safe construction sequence as the original edition.

Do not manually move items in the pickup chest or delete checkpoints while running. If the host or server is offline, the Turtle waits. Keep GPS, host, inventory network and the relevant construction chunks loaded. No chunk-loading mechanism is included.

## Validation

Local Lua tests: actual host and worker protocol, exact metadata, returns, both condenser layouts, wrong pickup contents, temporary shortage, restart after partial pickup (both devices), restart after placement and full simulated 135,248-block construction (4,448 verified host transfers). No live Tekkit SMP test yet; supervise first transfers and verify placement/claim rights in-game.
