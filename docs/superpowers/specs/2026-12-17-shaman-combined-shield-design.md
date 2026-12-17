# Shaman Combined Shield

**Status:** Approved design; awaiting spec review  
**Date:** 2026-12-17

## Goal

Add one Shaman-only `Shield` entry to Daylight UI's Cooldown Manager editor. The entry represents Water Shield and Lightning Shield together. It is considered active while either shield is active, so the existing missing-buff notification is shown only when neither shield is active and clears when either one is activated.

## Design

- Build the composite from all listed Lightning Shield ranks and Water Shield spell IDs in `CdmSpells.SHAMAN`.
- Expose the composite through `CdmCustom` under a stable key (`shield`) as a self aura, following the existing merged entries such as Seal and Blessing.
- Show it in the general Cooldown Manager editor tray only for Shamans who know at least one of the two shield families.
- Track the union of both families' aura IDs through the existing aura holder. Any matching shield aura counts as active.
- Keep Lightning Shield and Water Shield as separate editor entries. Do not migrate, rewrite, or automatically add anything to saved layouts; the player chooses where to add the new composite entry.
- Use the existing Buff missing display and notification settings for the composite. Do not introduce a new alert setting or behavior.
- Give the composite the localized name `Shield` and a stable Lightning Shield icon, matching the existing named composite entries' approach.

## Tests

- The composite exists only for Shamans and appears in the editor tray when either shield is known.
- Its tracked spell IDs include every Lightning Shield rank and Water Shield, while the two original entries still resolve independently.
- With the missing-buff alert enabled, it is missing when neither shield is active, active with Lightning Shield, active with Water Shield, and remains active when switching directly between them.
- Existing individual shield tracking remains unchanged.

## Out of scope

- Automatically adding the composite to any layout.
- Migrating existing Water Shield or Lightning Shield pieces in saved layouts.
- Changing the Cooldown Manager's notification settings or the tracking of other class buffs.
