# Forever Crafting Helper

A World of Warcraft: Forever addon that adds recipe checkboxes and a movable shopping list panel alongside your crafting window (`ProfessionsFrame`, `TradeSkillFrame`, and `CraftFrame`).

## Features

- **Recipe Queue & Checkboxes** — Check off multiple recipes directly from the scrolling list (or via the quick checkbox bar at the top of the panel) and adjust quantities with `-` / `+`.
- **Live Materials Needed** — Aggregates shared reagents across all queued recipes and subtracts what you already have in your **bags and bank** (with a clear `bags+bank/req` breakdown when bank items are counted).
- **Required Tools & Stations** — Flags required tools/stations (e.g., *Spinning Wheel*, *Anvil*, *Forge*, *Blacksmith Hammer*) above the materials list in red until met.
- **Auction House Scanner & One-Click Buy** — Click **Scan AH** to fetch live prices via `C_AuctionHouse` (with Auctionator fallback). Click any reagent row to jump straight to the AH **Buy** tab with the exact needed quantity pre-filled.
- **Multi-Profession Cost Optimizer** — Recursively compares buying finished materials vs. crafting them from cheaper sub-ingredients across:
  - **Tailoring** (bolts ↔ raw cloth)
  - **Mining / Blacksmithing / Smelting** (bars ↔ ore & alloys)
  - **Engineering** (multi-level parts ↔ bars, cloth, stone, ore)
  - **Leatherworking** (upgrading leathers & curing hides)
- **Persistent Queue & Bank Cache** — Saves your queued recipes and bank snapshot per character, and automatically re-scans your bank on open/change/close.

## Slash Commands

- `/fch` — Toggle the Crafting Helper window (draggable anywhere).
- `/fch clear` — Clear the queued recipes.
- `/fch reset` — Reset the window position beside the crafting window.
- `/fch bank` — Check bank cache status.
- `/fch debug` — Print crafting frame detection debug info.
