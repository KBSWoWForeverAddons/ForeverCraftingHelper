# Changelog

## [v1.1.1] - 2026-12-11

### Added
- Editable numeric quantity boxes in both the top quick-add bar and every **Queue** row (type any count `1`–`9999` directly instead of clicking `+` repeatedly).
- **`Crafting Helper`** toggle button docked in the top bar of the Auction House (right next to **Writs & Crates** when installed).
- Live schematic caching from `C_TradeSkillUI.GetRecipeSchematic()` whenever you open a crafting window, covering Engineering parts, Blacksmithing grinding stones, and any custom WoW Forever recipes.
- Standard vendor supply filtering (**Coal**, threads, dyes, fluxes, woods/stocks, **Salt**, vials, spices, base enchanting rods, **Blank Parchment**) — excluded from AH scans and totals, labeled **Vendor**.
- Added Blacksmithing Grinding Stones and Engineering Fused Wiring to the baseline crafting recipe table.
- Added `/fch clearbank` and bank cache age readout in `/fch bank`, plus expanded `/fch debug` bag/bank counts.

### Changed
- Intermediate materials (bolts, bars, parts, leathers) are now only expanded into sub-ingredients if your character has learned that recipe.
- Both `Buy X`, `< Craft`, and `Ready` rows now clearly display the `bags+bank/req` breakdown when bank stock is counted.
- Replaced the obscured `List` button on the crafting window with a prominent **`Crafting Helper`** button next to the `X` close button.

### Fixed
- Fixed sub-recipe cost evaluation skipping recipes that contain vendor items (e.g., *Weak Flux* in Copper/Bronze Tubes, *Coal* in Steel Bars, *Salt* in Cured Hides).

## [v1.1.0] - 2026-12-11

### Added
- Recipe queue checkboxes on crafting rows (`ProfessionsFrame`, `TradeSkillFrame`, `CraftFrame`) plus a quick-add checkbox bar for the selected recipe.
- Live **Materials Needed** panel subtracting both bag and bank stock (with `bags+bank/req` breakdown).
- Required tools and crafting station tracking (`Requires: Spinning Wheel`, *Anvil*, *Forge*, *Blacksmith Hammer*, etc.).
- Live Auction House scanner (**Scan AH**) with optional **Auctionator** fallback and one-click buy that switches to the AH **Buy** tab and pre-fills the needed quantity.
- Recursive multi-profession cost optimizer comparing finished materials vs. crafting from cheaper sub-ingredients across Tailoring, Mining/Blacksmithing/Smelting, Engineering, and Leatherworking.
- Custom `64×64` in-game addon icon.
- Slash commands: `/fch`, `/fch clear`, `/fch reset`, `/fch bank`, `/fch debug`.

### Fixed
- Handled WoW Forever's `ProfessionsFrame` + `C_TradeSkillUI` API and modern `TRADE_SKILL_LIST_UPDATE` events.
- Kept the Crafting Helper window draggable and consistently sized across Tailoring and the Auction House.
- Added a final bank snapshot on `BANKFRAME_CLOSED` to prevent stale bank counts from double-counting withdrawn items.
