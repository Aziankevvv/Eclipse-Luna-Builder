# Eclipse Luna oxygen room

The original 226 × 64 × 226 orbital schematic has one connected upper
interior of 247,456 air blocks (central casino, four outer halls and
connecting corridors). The central lower chamber and the two-block
underfloor cavity contain another 23,672 and 6,940 air blocks respectively.

A single central equipment room can supply this combined space without
placing machines in the public halls. The other four isolated lower
chambers and their floor cavities are deliberately not included. They
would need their own air connections or sealing.

The original plan was checked as a solid-block voxel model, not a scan of
a modified live server. All coordinates below are relative to the **lower
northwest schematic origin** (X, Y, Z). Verify the existing world before
changing any block.

## In-game preview

Install Overlay Glasses and, for GPS, a wireless modem in a Neural
Interface. Open it using its Neural Connector. This standalone program
only draws the plan; it never changes the world or sends commands to
construction Turtles.

```text
wget https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/luna_oxygen_overlay.lua
luna_oxygen_overlay 0 100 0
```

Replace the example coordinates with the original build origin. Stand
still near the central dome during calibration. If GPS is unavailable,
run with `manual` after the three origin coordinates and enter the exact
decimal F3 player XYZ (not the coordinates of the block being targeted).
If the preview is offset vertically, use + / - to shift by 0.25 blocks or
pass a fourth mode argument followed by a numeric Y correction. R
re-anchors the display near your current position. Plethora's rendering
range may require standing near the installation.

* **0**: entire 384-sealer layout.
* **1–8**: individual 48-sealer bank with exact blocks and facing marks.
* **F**: foundation outline.
* **V**: grating shafts only.
* **Q**: exit and remove this program's overlay.

## Installation dimensions

* Platform: X+95 through X+130, Y+12, Z+98 through Z+127 (36 × 30).
* Machines: Y+13, Z+101 through Z+124; the 16 sealer rows are the
  odd X offsets 97 through 127.
* Each bank has an oxygen line at X+98, +102, +106, +110, +114, +118,
  +122 or +126. Lines run Z+100 through Z+124.
* The west sealer row faces SOUTH (+Z); the east row faces NORTH (-Z).
  The blue oxygen line runs between the rows, and power is supplied from
  the opposite sides. Yellow power lines at even offsets 96, 100, ...,
  128 join at Z+126. Provide sufficient independent power feeds.
* Tank at Z+98, facing a pair of Liquid Translocators at Z+99
  (one attached to the tank and one to the Galacticraft Fluid Pipe).
  Upgrade each output with glowstone and verify the actual transfer rate.
* Replace only the internal floor blocks at X+83..84 and X+141..142,
  Z+112..113, on both Y+18 and Y+21 with **plain Galacticraft Grating**.
  These sixteen grating blocks join the upper halls to the central
  equipment room through the existing cavity. Never cut the outside hull.
* Keep all sealer top faces and the air path above them unobstructed.

The internal layout contains 384 sealers, 200 fluid pipes, 258 initial
power cable positions, eight tank/puffer positions, eight pairs of Liquid
Translocators, sixteen grating blocks and 1,080 platform blocks. External
supply lines, access and lighting are additional.

## Capacity and supply

The combined connected volume before the platform and machines is
278,068 air blocks. Using roughly 800 air blocks per Oxygen Sealer as a
planning rule gives 348 units; 384 provide space for a reserve. Actual
capacity depends on Galacticraft's reachability checks, any changes to
the world, power, oxygen supply and loaded chunks. This is not a
guarantee that a damaged or incomplete hull will seal.

At the standard MC 1.12 code's unsealed/sealed consumption of 12/2 oxygen
units per tick, 384 sealers need 4,608/768 units per tick. Each 48-unit
bank needs 576/96 units per tick. Supply these eight branches
independently and check their live rates. After the whole intended space
is sealed, test disabling one bank at a time if you want to reduce oxygen
consumption, and re-enable it if sealing fails. Keep the whole intended
air volume loaded on the server while testing; an unloaded chunk can be
treated as a solid edge.

References: [Galacticraft sealer code](https://github.com/micdoodle8/Galacticraft/blob/MC1.12/src/main/java/micdoodle8/mods/galacticraft/core/tile/TileEntityOxygenSealer.java),
[seal reachability](https://github.com/micdoodle8/Galacticraft/blob/MC1.12/src/main/java/micdoodle8/mods/galacticraft/core/fluid/ThreadFindSeal.java),
[grating permeability](https://github.com/micdoodle8/Galacticraft/blob/MC1.12/src/main/java/micdoodle8/mods/galacticraft/core/blocks/BlockGrating.java),
[Plethora method reference](https://plethora.madefor.cc/methods.html).
