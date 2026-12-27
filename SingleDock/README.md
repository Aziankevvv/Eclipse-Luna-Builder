# Single Crystal Chest edition

One chest directly below the Turtle is the **pickup, fuel and return dock**. The host supplies it from any registered dedicated resource inventory (including compatible Energy Condensers). The 135,248-block blueprint is unchanged.

## 1. Physical setup

- Place the Crystal Chest west of the station: its X coordinate must be at least two blocks west of the origin X. The Turtle sits directly on it. Its actual GPS coordinates are saved during setup, so its Z and Y need not be predetermined.
- Activate a Wired Modem Block on that chest. Connect it and the resource inventories to the dedicated construction host through networking cable. The host and moving Turtle also need Ender Modems.
- Keep the west service flight column at the dock's X clear, including the entire station's Z span and the vertical route up to the station. Keep the four GPS hosts and relevant chunks loaded.
- Put **Blocks of Coal** in the Crystal Chest or a registered resource chest/Condenser. The host uses them automatically; each coal block provides 800 movement fuel. Give the Turtle at least two units of initial fuel manually, then empty its inventory. Unlimited-fuel worlds do not require fuel.
- Keep this dock exclusive to the program. It uses slots 1–16 as staging and slots 17 onwards for fuel stock and returned blocks. Do not pipe into or remove from this dock during a run. Replenish fuel through a separate resource inventory on the network, or pause before manually restocking. Leave ample empty slots for returns.

## 2. Install both programs

On host:

```text
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/SingleDock/Host/luna_host.lua luna_host.lua
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/SingleDock/Host/startup.lua startup.lua
```

On Turtle:

```text
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/SingleDock/Turtle/luna_worker.lua luna_worker.lua
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/SingleDock/Turtle/startup.lua startup.lua
```

If replacing an earlier, **unstarted** edition, back up and remove only its old program files before downloading. Do not delete any checkpoint or change editions during construction. Separate state files and protocol are used.

## 3. Configure and run

1. On host, `luna_host peripherals` lists connected inventories. Use `id` on both computers.
2. On host, `luna_host setup TURTLE_ID DOCK_PERIPHERAL`. The program checks the chest has at least 32 slots and safely moves any staging contents to storage slots. Use a Crystal Chest with 108 slots.
3. On host, `luna_host addstores ALL` registers compatible inventories on your dedicated network. Alternatively use `luna_host addstore NAME` for individual sources. Check with `luna_host stores`. The dock is already registered internally. Energy Condenser MK2 (84 slots) uses only outputs 43–84. For the 91-slot MK1, register a configured target explicitly: `luna_host condenser NAME minecraft:concrete@7` or `luna_host condenser NAME minecraft:coal_block@0`. Set its target and supply EMC yourself.
4. On Turtle, while standing directly on the dock, run `gps locate` and `luna_worker setup 2150 160 6200 HOST_ID` (replace the coordinates if your origin differs). This saves the dock location.
5. Reboot both. On the host dashboard press S to start, P to pause, R to refresh. Supervise the first material transfer.

The host first archives any returned items into the upper chest slots, then takes those items before external storage and fills an exact batch of up to 15 material stacks plus one fuel stack. The Turtle takes the staged items only, refuels, builds, and returns unused materials to the same chest on the next refill and at completion. The program does not dig existing blocks.

## 4. Restart safety

The host journals PREP, FILL and READY. It verifies source/destination quantities when rearranging the chest internally. READY is saved twice before collection. The Turtle verifies inventory plus remaining staged stock against the recorded manifest; fuel is not burned until collection has been committed. GPS restores its actual position and the saved cursor restores construction progress. If fuel or material is unavailable, the host waits for stock. If the chest is full, an unexpected item appears, or internal slot transfer is unsupported by the server, construction stops instead of blindly moving items.

Local Lua simulation covers finite fuel and unlimited fuel, partial pickup and fuel pickup power loss, placement power loss, return to dock, and the full blueprint. Live Tekkit SMP testing remains necessary.
