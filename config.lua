local ADDON_NAME, ns = ...

ns.ADDON_NAME = ADDON_NAME
ns.VERSION = "1.0.0"
ns.ICON_TEXTURE = "Interface\\Icons\\Spell_Arcane_MindMastery"

-- Modular tab definitions across resource types (Mana, Rage, Energy).
-- Tabs displayed for the player are selected dynamically based on class.
ns.TAB_DEFS = {
    heal = {
        id = "heal",
        label = "Healing",
        power_type = 0, -- Mana
        resource_name = "Mana",
        cost_label = "Mana",
        prio_heal = true,
        supports_overheal = true,
        x_label = "Heal per Second (HPS)",
        x_short = "HPS",
        y_label = "Heal per Mana (HPM)",
        y_short = "HPM",
        free_label = "Free (inf)",
        effect_word = "Heal",
    },
    damage = {
        id = "damage",
        label = "Damage",
        power_type = 0, -- Mana
        resource_name = "Mana",
        cost_label = "Mana",
        prio_heal = false,
        supports_overheal = false,
        x_label = "Damage per Second (DPS)",
        x_short = "DPS",
        y_label = "Damage per Mana (DPM)",
        y_short = "DPM",
        free_label = "Free (inf)",
        effect_word = "Damage",
    },
    rage = {
        id = "rage",
        label = "Rage",
        power_type = 1, -- Rage
        resource_name = "Rage",
        cost_label = "Rage",
        prio_heal = false,
        supports_overheal = false,
        x_label = "Damage per Second (DPS)",
        x_short = "DPS",
        y_label = "Damage per Rage (DPR)",
        y_short = "DPR",
        free_label = "Free (inf)",
        effect_word = "Damage",
    },
    energy = {
        id = "energy",
        label = "Energy",
        power_type = 3, -- Energy
        resource_name = "Energy",
        cost_label = "Energy",
        prio_heal = false,
        supports_overheal = false,
        use_max_combo_points = true,
        x_label = "Damage per Second (DPS)",
        x_short = "DPS",
        y_label = "Damage per Energy (DPE)",
        y_short = "DPE",
        free_label = "Free (inf)",
        effect_word = "Damage",
    },
}

-- Tabs shown for each WoW class.
ns.CLASS_TABS = {
    DRUID   = { "heal", "damage", "rage", "energy" },
    WARRIOR = { "rage" },
    ROGUE   = { "energy" },
    PRIEST  = { "heal", "damage" },
    PALADIN = { "heal", "damage" },
    SHAMAN  = { "heal", "damage" },
    MAGE    = { "damage", "heal" },
    WARLOCK = { "damage", "heal" },
    HUNTER  = { "damage", "heal" },
}

-- Default expected overhealing percentages sourced from DoubleZug's WoW Forever
-- Priest, Druid, Shaman, and Paladin healing spreadsheets.
ns.DEFAULT_OVERHEAL_BY_SPID = {
    -- Priest
    renew                = 25,
    greater_heal         = 25,
    heal                 = 25,
    prayer_of_healing    = 35,
    penance              = 25,
    binding_heal         = 25,
    flash_heal           = 25,
    prayer_of_mending    = 15,

    -- Druid
    healing_touch        = 20,
    rejuvenation         = 25,
    rejuvenation_2       = 25,
    regrowth             = 25,
    regrowth_2           = 25,
    wild_growth          = 50,
    tranquility          = 40,

    -- Shaman
    riptide              = 25,
    chain_heal           = 25,
    healing_wave         = 20,
    lesser_healing_wave  = 15,
    healing_stream_totem = 50,

    -- Paladin
    flash_of_light       = 15,
    holy_light           = 20,
    holy_shock           = 15,
    lights_vigil         = 25,
}

local default_overheal_by_base_id = {
    -- Priest fallbacks
    [139]     = 25, -- Renew
    [2060]    = 25, -- Greater Heal
    [2054]    = 25, -- Heal
    [596]     = 35, -- Prayer of Healing
    [402174]  = 25, -- Penance
    [401937]  = 25, -- Binding Heal
    [2061]    = 25, -- Flash Heal
    [401859]  = 15, -- Prayer of Mending
    [33076]   = 15, -- Prayer of Mending (TBC)

    -- Druid fallbacks
    [5185]    = 20, -- Healing Touch
    [774]     = 25, -- Rejuvenation
    [417057]  = 25, -- Rejuvenation (alt)
    [8936]    = 25, -- Regrowth
    [436937]  = 25, -- Regrowth (alt)
    [408120]  = 50, -- Wild Growth
    [740]     = 40, -- Tranquility

    -- Shaman fallbacks
    [408521]  = 25, -- Riptide
    [1064]    = 25, -- Chain Heal
    [331]     = 20, -- Healing Wave
    [8004]    = 15, -- Lesser Healing Wave
    [5394]    = 50, -- Healing Stream Totem

    -- Paladin fallbacks
    [19750]   = 15, -- Flash of Light
    [635]     = 20, -- Holy Light
    [20473]   = 15, -- Holy Shock (Vanilla/TBC)
    [1311606] = 15, -- Holy Shock (Forever)
    [1310911] = 25, -- Light's Vigil (Forever)
}

function ns.BuildDefaultOverhealTable()
    if not SpellCoda or not SpellCoda.spids then return end
    for spid_name, pct in pairs(ns.DEFAULT_OVERHEAL_BY_SPID) do
        local base_id = SpellCoda.spids[spid_name]
        if base_id then
            default_overheal_by_base_id[base_id] = pct
        end
    end
end

-- High-contrast palette chosen for both plot lines/dots and colored legend text
-- against a dark chart background.
ns.PALETTE = {
    { 0.31, 0.76, 0.97 }, -- Sky Blue
    { 1.00, 0.84, 0.31 }, -- Warm Gold
    { 1.00, 0.43, 0.43 }, -- Coral Red
    { 0.36, 0.90, 0.54 }, -- Mint Green
    { 0.77, 0.55, 1.00 }, -- Soft Violet
    { 1.00, 0.62, 0.27 }, -- Tangerine
    { 0.24, 0.90, 0.82 }, -- Turquoise
    { 1.00, 0.44, 0.72 }, -- Hot Pink
    { 0.72, 0.95, 0.33 }, -- Lime
    { 0.49, 0.61, 1.00 }, -- Periwinkle
    { 1.00, 0.70, 0.54 }, -- Peach
    { 0.90, 0.45, 0.90 }, -- Orchid
    { 1.00, 0.94, 0.54 }, -- Pale Yellow
    { 0.47, 0.88, 0.71 }, -- Seafoam
    { 1.00, 0.56, 0.56 }, -- Salmon
    { 0.60, 0.84, 1.00 }, -- Ice Blue
}

ns.DEFAULTS = {
    active_tab = nil, -- auto-selected per class on first run
    aoe_targets = 2,
    width = 800,
    height = 540,
    point = nil, -- saved as { point, relativePoint, x, y }
    minimap = {
        hide = false,
    },
    hidden_spells = {
        heal = {},
        damage = {},
        rage = {},
        energy = {},
    },
    mana_weight = {
        heal = 0.50,
        damage = 0.50,
        rage = 0.50,
        energy = 0.50,
    },
    overheal_pct = {}, -- [base_id] = 0..99
}

local function copy_defaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then
                dst[k] = {}
            end
            copy_defaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

function ns.GetPlayerClass()
    local _, cls = UnitClass("player")
    return cls or "PRIEST"
end

function ns.GetClassTabs()
    local cls = ns.GetPlayerClass()
    local ids = ns.CLASS_TABS[cls] or { "heal", "damage" }
    local list = {}
    for _, id in ipairs(ids) do
        local def = ns.TAB_DEFS[id]
        if def then
            list[#list + 1] = def
        end
    end
    return list
end

function ns.ClampTargets(val)
    local n = math.floor((tonumber(val) or 2) + 0.5)
    if n < 1 then n = 1 end
    if n > 99 then n = 99 end
    return n
end

function ns.ClampOverheal(val)
    local n = math.floor((tonumber(val) or 0) + 0.5)
    if n < 0 then n = 0 end
    if n > 99 then n = 99 end
    return n
end

function ns.InitDB()
    if type(SpellCodaGraphDB) ~= "table" then
        SpellCodaGraphDB = {}
    end
    copy_defaults(SpellCodaGraphDB, ns.DEFAULTS)

    -- Migrate legacy bar tab IDs / weights / "max" AoE target string cleanly
    if SpellCodaGraphDB.active_tab == "heal_bars" then
        SpellCodaGraphDB.active_tab = "heal"
    elseif SpellCodaGraphDB.active_tab == "damage_bars" then
        SpellCodaGraphDB.active_tab = "damage"
    end
    if type(SpellCodaGraphDB.bar_mana_weight) == "table" then
        if SpellCodaGraphDB.bar_mana_weight.heal ~= nil then
            SpellCodaGraphDB.mana_weight.heal = SpellCodaGraphDB.bar_mana_weight.heal
        end
        if SpellCodaGraphDB.bar_mana_weight.damage ~= nil then
            SpellCodaGraphDB.mana_weight.damage = SpellCodaGraphDB.bar_mana_weight.damage
        end
        SpellCodaGraphDB.bar_mana_weight = nil
    end

    if SpellCodaGraphDB.aoe_targets == "max" then
        SpellCodaGraphDB.aoe_targets = 5
    else
        SpellCodaGraphDB.aoe_targets = ns.ClampTargets(SpellCodaGraphDB.aoe_targets)
    end

    -- Ensure active_tab is valid for this character's class
    local class_tabs = ns.GetClassTabs()
    local tab_valid = false
    for _, t in ipairs(class_tabs) do
        if t.id == SpellCodaGraphDB.active_tab then
            tab_valid = true
            break
        end
    end
    if not tab_valid and class_tabs[1] then
        SpellCodaGraphDB.active_tab = class_tabs[1].id
    end

    ns.db = SpellCodaGraphDB
end

function ns.GetTabDef(tab_id)
    local class_tabs = ns.GetClassTabs()
    local wanted = tab_id or (ns.db and ns.db.active_tab) or (class_tabs[1] and class_tabs[1].id)
    for _, tab in ipairs(class_tabs) do
        if tab.id == wanted then
            return tab
        end
    end
    return class_tabs[1] or ns.TAB_DEFS.heal
end

function ns.IsSpellHidden(tab_id, base_id)
    if not ns.db or not ns.db.hidden_spells then
        return false
    end
    local bucket = ns.db.hidden_spells[tab_id]
    return bucket and bucket[base_id] == true or false
end

function ns.SetSpellHidden(tab_id, base_id, hidden)
    if not ns.db then return end
    if type(ns.db.hidden_spells[tab_id]) ~= "table" then
        ns.db.hidden_spells[tab_id] = {}
    end
    ns.db.hidden_spells[tab_id][base_id] = hidden and true or nil
end

function ns.GetManaWeight(tab_id)
    if not ns.db or type(ns.db.mana_weight) ~= "table" then
        return 0.50
    end
    local w = tonumber(ns.db.mana_weight[tab_id])
    if not w or w ~= w then
        return 0.50
    end
    if w < 0 then return 0 end
    if w > 1 then return 1 end
    return w
end

function ns.SetManaWeight(tab_id, weight)
    if not ns.db then return end
    if type(ns.db.mana_weight) ~= "table" then
        ns.db.mana_weight = {}
    end
    local w = tonumber(weight) or 0.50
    if w < 0 then w = 0 elseif w > 1 then w = 1 end
    ns.db.mana_weight[tab_id] = w
end

function ns.GetDefaultOverhealPct(base_id)
    if not base_id then return 0 end
    return default_overheal_by_base_id[base_id] or 0
end

function ns.GetOverhealPct(base_id)
    if not base_id then return 0 end
    if ns.db and type(ns.db.overheal_pct) == "table" and ns.db.overheal_pct[base_id] ~= nil then
        return ns.ClampOverheal(ns.db.overheal_pct[base_id])
    end
    return ns.GetDefaultOverhealPct(base_id)
end

function ns.SetOverhealPct(base_id, pct)
    if not ns.db or not base_id then return end
    if type(ns.db.overheal_pct) ~= "table" then
        ns.db.overheal_pct = {}
    end
    local clamped = ns.ClampOverheal(pct)
    if clamped == ns.GetDefaultOverhealPct(base_id) then
        ns.db.overheal_pct[base_id] = nil
    else
        ns.db.overheal_pct[base_id] = clamped
    end
end

function ns.ResetAllOverhealToDefaults()
    if not ns.db then return end
    ns.db.overheal_pct = {}
end

function ns.GetSpellNameSafe(spell_id)
    if C_Spell and C_Spell.GetSpellName then
        return C_Spell.GetSpellName(spell_id)
    end
    if GetSpellInfo then
        return (GetSpellInfo(spell_id))
    end
    return tostring(spell_id)
end

function ns.GetSpellTextureSafe(spell_id)
    if C_Spell and C_Spell.GetSpellTexture then
        return C_Spell.GetSpellTexture(spell_id)
    end
    if GetSpellInfo then
        return select(3, GetSpellInfo(spell_id))
    end
    return ns.ICON_TEXTURE
end

function ns.FormatNumber(val)
    if not val or val ~= val then
        return "0"
    end
    if val == math.huge or val == -math.huge then
        return "inf"
    end
    local abs_val = math.abs(val)
    if abs_val >= 10000 then
        return string.format("%.1fk", val / 1000)
    elseif abs_val >= 100 then
        return string.format("%.0f", val)
    elseif abs_val >= 10 then
        return string.format("%.1f", val)
    else
        return string.format("%.2f", val)
    end
end
