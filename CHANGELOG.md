# Changelog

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
