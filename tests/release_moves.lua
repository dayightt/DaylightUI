-- Changes since the last release that move a returning player's setup on
-- purpose, each with why. Changing a default moves everyone who never touched
-- it, so first try an upgrade step that keeps existing profiles on the old value
-- (tests/test_release_moves.lua then passes without an entry here).
-- values: "Module.path" (or "general.path") -> why.
-- frames: a movable frame's key ("unitframes.player") -> why.
-- plates: a case ("defaults", or "<piece>@<spot>"), "<case>|<piece>", or
-- "*|<piece>" for one piece in every case -> why.
-- Emptied at each release, when tests/release_snapshot.lua writes the new snapshot.
return {
    values = {
        ["general.lastNames.character"] = "the on/off switch became a name style; true reads as full and false as first, so the same name shows",
        ["general.lastNames.focus"] = "the on/off switch became a name style; true reads as full and false as first, so the same name shows",
        ["general.lastNames.focustarget"] = "the on/off switch became a name style; true reads as full and false as first, so the same name shows",
        ["general.lastNames.inspect"] = "the on/off switch became a name style; true reads as full and false as first, so the same name shows",
        ["general.lastNames.nameplates"] = "the on/off switch became a name style; true reads as full and false as first, so the same name shows",
        ["general.lastNames.party"] = "the on/off switch became a name style; true reads as full and false as first, so the same name shows",
        ["general.lastNames.partyTarget"] = "the on/off switch became a name style; true reads as full and false as first, so the same name shows",
        ["general.lastNames.pet"] = "the on/off switch became a name style; true reads as full and false as first, so the same name shows",
        ["general.lastNames.player"] = "the on/off switch became a name style; true reads as full and false as first, so the same name shows",
        ["general.lastNames.raid"] = "the on/off switch became a name style; true reads as full and false as first, so the same name shows",
        ["general.lastNames.target"] = "the on/off switch became a name style; true reads as full and false as first, so the same name shows",
        ["general.lastNames.targettarget"] = "the on/off switch became a name style; true reads as full and false as first, so the same name shows",
        ["general.lastNames.threat"] = "the on/off switch became a name style; true reads as full and false as first, so the same name shows",
        ["general.lastNames.tooltip"] = "the on/off switch became a name style; true reads as full and false as first, so the same name shows",
    },
    frames = {},
    plates = {},
}
