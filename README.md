# SpellCoda Graph

An extension addon for **[SpellCoda](https://www.curseforge.com/wow/addons/spellcoda)** that plots your character's known spells and ranks on an interactive scatter graph of throughput vs. resource efficiency.

Supports **WoW Forever**, **Classic Era**, and **TBC Classic**.

## Features

- **Class-Aware Resource Tabs:**
  - **Healing** (`HPS` vs. `HPM`) and **Damage** (`DPS` vs. `DPM`) for mana classes (includes absorbs as heals and evaluates HoTs/DoTs over their full duration using cast-time efficiency).
  - **Rage** (`DPS` vs. `DPR`) and **Energy** (`DPS` vs. `DPE`, with 5 CP finishers) shown automatically on relevant classes (Druid, Warrior, Rogue).
- **Rank Curves by Spell Family:** All known ranks of each spell share a distinct color, are labeled with small rank numbers, and are connected by a matching line.
- **Live Priority Ratio Slider:** Slide smoothly between **100% Throughput (HPS/DPS)** and **100% Efficiency (HPM/DPM/DPR/DPE)** to highlight the best spells for your current priority via:
  - **Rotating Labeled % Contour Lines** (`100%`, `95%`, `90%`, `80%`, ...) showing which spells sit within 5–10% of the `#1` spell.
  - **Top-Heavy Dot Sizing & Opacity** (`4 px` to `17 px`) plus a gold halo around the `#1` spell.
  - **Live Best-Rank Scores** in the side legend and status bar.
- **Free (`0`-Cost) Top Strip:** Zero-cost spells (such as *Desperate Prayer* or Clearcasting/Inner Focus procs) appear in a dedicated top strip at their true HPS/DPS without distorting the efficiency axis.
- **Custom AoE Target Count:** Enter any target count (`1–99`, default `2`) to scale AoE and multi-target spells (capped at each spell's max targets where applicable).
- **Per-Spell Overhealing % (Healing Tab):** Adjust expected overhealing (`0–99%`) per spell family directly in the legend to devalue HoTs/AoE heals cleanly. Seeded with **DoubleZug's** WoW Forever healing spreadsheet defaults, auto-saved per character, with a one-click **`Reset OH`** button (`Shift-click` to zero all).
- **Interactive Legend & Rich Tooltips:** Click spell names to toggle them on/off (axes auto-fit to visible spells), hover to highlight an entire rank curve, and hover any dot for full SpellCoda stat breakdowns.

## Requirements

- **[SpellCoda](https://www.curseforge.com/wow/addons/spellcoda)** (Required Dependency)

## Usage

- **Minimap Button / Addon Compartment:** Left-click to toggle the graph window; right-click to force a refresh.
- **Slash Commands:**
  - `/scgraph` or `/scg` — Toggle window
  - `/scg heal` — Open Healing tab
  - `/scg dmg` — Open Damage tab
  - `/scg rage` — Open Rage tab (Warrior / Druid)
  - `/scg energy` — Open Energy tab (Rogue / Druid)
  - `/scg refresh` — Force recalculate spells
  - `/scg reset` — Reset window size and position

## Credits

- Powered by **[SpellCoda](https://www.curseforge.com/wow/addons/spellcoda)**'s calculation engine.
- Default per-spell overhealing percentages sourced from **DoubleZug's** WoW Forever healing spreadsheets.
