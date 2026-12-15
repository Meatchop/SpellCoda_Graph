local _, ns = ...

local Data = {}
ns.Data = Data

local bit_band = bit.band
local bit_bor = bit.bor
local bit_bnot = bit.bnot
local bit_lshift = bit.lshift
local math_min = math.min
local math_max = math.max
local math_huge = math.huge

local INFO_SCHEMA = {
    "expected",
    "expected_st",
    "expected_optimistic",
    "expected_direct_st",
    "expected_ot_st",
    "expected_direct",
    "expected_ot",
    "effect_per_sec",
    "effect_per_cost",
    "aoe_to_single_ratio",
    "longest_ot_duration",
    "num_direct_effects",
    "num_periodic_effects",
}

local STATS_SCHEMA = {
    "cast_time",
    "cost",
    "cost_actual",
    "direct_jumps",
    "direct_jump_amp",
    "periodic_jumps",
    "periodic_jump_amp",
    "crit",
    "hit",
}

local heal_feed = nil
local dmg_feed = nil
local heal_tracked = {}
local dmg_tracked = {}
local known_dirty = true
local active_mode_prio_heal = true
local on_external_update_cb = nil

-- Ground-targeted / channeled AoE spells whose periodic or direct component
-- lacks comp_flags.unbounded_aoe in SpellCoda's generated data.
local UNBOUNDED_AOE_BY_SPID = {
    hurricane          = { periodic = true },
    blizzard           = { periodic = true },
    flamestrike        = { direct = true, periodic = true },
    rain_of_fire       = { periodic = true },
    hellfire           = { periodic = true },
    consecration       = { periodic = true },
    volley             = { periodic = true },
    mind_sear          = { periodic = true },
    seed_of_corruption = { direct = true },
    living_bomb        = { direct = true },
}

local unbounded_aoe_fallback_by_base_id = {
    [16914]  = { periodic = true },                  -- Hurricane
    [10]     = { periodic = true },                  -- Blizzard
    [2120]   = { direct = true, periodic = true },   -- Flamestrike
    [5740]   = { periodic = true },                  -- Rain of Fire
    [1949]   = { periodic = true },                  -- Hellfire
    [26573]  = { periodic = true },                  -- Consecration
    [1510]   = { periodic = true },                  -- Volley
    [413259] = { periodic = true },                  -- Mind Sear
    [27243]  = { direct = true },                    -- Seed of Corruption (explosion)
    [400613] = { direct = true },                    -- Living Bomb (explosion)
}

local function build_aoe_fallback_table()
    if not SpellCoda or not SpellCoda.spids then return end
    for name, spec in pairs(UNBOUNDED_AOE_BY_SPID) do
        local base_id = SpellCoda.spids[name]
        if base_id then
            unbounded_aoe_fallback_by_base_id[base_id] = spec
        end
    end
end

local function is_finite_positive(n)
    return type(n) == "number" and n == n and n > 0 and n < math_huge
end

local function is_spell_known_by_player(spell_id, spell)
    if IsSpellKnownOrOverridesKnown then
        if IsSpellKnownOrOverridesKnown(spell_id) then
            return true
        end
    elseif C_SpellBook and C_SpellBook.IsSpellKnown then
        if C_SpellBook.IsSpellKnown(spell_id) then
            return true
        end
    elseif IsSpellKnown then
        if IsSpellKnown(spell_id) then
            return true
        end
    end
    if IsPlayerSpell and IsPlayerSpell(spell_id) then
        return true
    end
    -- Handle innate form-granted abilities (e.g. Druid Bear/Cat spells learned with form)
    if spell and spell.train == -1 and spell.learned_with and IsPlayerSpell then
        for _, req_id in ipairs(spell.learned_with) do
            if IsPlayerSpell(req_id) then
                return true
            end
        end
    end
    return false
end

local function is_heal_or_absorb(spell, spell_flags)
    return bit_band(spell.flags or 0, bit_bor(spell_flags.heal, spell_flags.absorb)) ~= 0
end

local function should_exclude_base_spell(spell, spell_flags)
    local flags = spell.flags or 0
    local excluded = bit_bor(
        spell_flags.pet or 0,
        spell_flags.weapon_skill or 0,
        spell_flags.weapon_enchant or 0
    )
    if bit_band(flags, excluded) ~= 0 then
        return true
    end
    -- Exclude basic Auto Attack / Wand Shoot / Auto Shot, but KEEP on-next-attack
    -- rage abilities like Maul, Heroic Strike, and Cleave.
    if bit_band(flags, spell_flags.uses_attack_speed or 0) ~= 0
        and bit_band(flags, spell_flags.on_next_attack or 0) == 0
    then
        return true
    end
    local eval_ok = bit_band(flags, spell_flags.eval or 0) ~= 0
    if not eval_ok and spell.healing_version then
        eval_ok = bit_band(spell.healing_version.flags or 0, spell_flags.eval or 0) ~= 0
    end
    return not eval_ok
end

local function calc_jump_multiplier(jumps, jump_amp, target_count)
    if not jumps or jumps <= 0 then
        return 1.0, 1
    end
    local max_targets = 1 + jumps
    local used_jumps = math_min(jumps, math_max(0, target_count - 1))
    local amp = jump_amp or 1.0
    local mult = 1.0
    if amp == 1.0 then
        mult = 1.0 + used_jumps
    else
        local term = 1.0
        for _ = 1, used_jumps do
            term = term * amp
            mult = mult + term
        end
    end
    return mult, max_targets
end

local function compute_scaled_expected(spell, info, stats, aoe_targets, comp_flags)
    local expected_st = info.expected_st or info.expected or 0
    local expected_opt = info.expected_optimistic or info.expected or expected_st
    local direct_st = info.expected_direct_st or 0
    local ot_st = info.expected_ot_st or 0

    local fb = spell.base_id and unbounded_aoe_fallback_by_base_id[spell.base_id]
    local direct_unbounded_native = spell.direct and bit_band(spell.direct.flags or 0, comp_flags.unbounded_aoe or 0) ~= 0
    local ot_unbounded_native = spell.periodic and bit_band(spell.periodic.flags or 0, comp_flags.unbounded_aoe or 0) ~= 0
    local direct_unbounded = direct_unbounded_native or (fb ~= nil and fb.direct == true and direct_st > 0)
    local ot_unbounded = ot_unbounded_native or (fb ~= nil and fb.periodic == true and ot_st > 0)

    local direct_jumps = (stats and stats.direct_jumps) or 0
    local ot_jumps = (stats and stats.periodic_jumps) or 0

    local is_aoe = false
    local is_unbounded = false
    local max_targets = nil

    if direct_unbounded or ot_unbounded then
        is_aoe = true
        is_unbounded = true
    end
    if direct_jumps > 0 then
        is_aoe = true
        max_targets = math_max(max_targets or 1, 1 + direct_jumps)
    end
    if ot_jumps > 0 then
        is_aoe = true
        max_targets = math_max(max_targets or 1, 1 + ot_jumps)
    end

    -- Detect special multi-target abilities handled by SpellCoda custom hooks
    -- (e.g. Prayer of Mending) where optimistic expectation exceeds single-target.
    local special_ratio = nil
    if not is_aoe and expected_st > 0 and expected_opt > expected_st * 1.001 then
        is_aoe = true
        special_ratio = expected_opt / expected_st
        max_targets = math.floor(special_ratio + 0.5)
    end

    if not is_aoe then
        return expected_st, expected_st, false, 1.0, 1, 1, false
    end

    local target_n = ns.ClampTargets(aoe_targets)
    local scaled_direct = direct_st
    local scaled_ot = ot_st

    if direct_unbounded then
        scaled_direct = direct_st * target_n
    elseif direct_jumps > 0 then
        local mult = calc_jump_multiplier(direct_jumps, stats.direct_jump_amp, target_n)
        scaled_direct = direct_st * mult
    end

    if ot_unbounded then
        scaled_ot = ot_st * target_n
    elseif ot_jumps > 0 then
        local mult = calc_jump_multiplier(ot_jumps, stats.periodic_jump_amp, target_n)
        scaled_ot = ot_st * mult
    end

    local expected
    if special_ratio then
        expected = expected_st * math_min(target_n, special_ratio)
    else
        local base_sum = direct_st + ot_st
        if base_sum > 0 then
            expected = scaled_direct + scaled_ot
        else
            expected = expected_st
        end
    end

    local eff_targets = is_unbounded and target_n or math_min(target_n, max_targets or target_n)
    local eff_mult = expected_st > 0 and (expected / expected_st) or 1.0
    return expected, expected_st, true, eff_mult, eff_targets, max_targets, is_unbounded
end

local function build_eval_flags(base_flags, use_max_cp)
    local flags = base_flags or 0
    if not SpellCoda or not SpellCoda.evaluation_flags then
        return flags
    end
    local ef = SpellCoda.evaluation_flags
    if ef.assume_single_effect then
        flags = bit_band(flags, bit_bnot(ef.assume_single_effect))
    end
    if ef.num_combo_points_bit_start then
        -- Clear existing 3-bit combo-point slot
        local cp_mask = bit_lshift(7, ef.num_combo_points_bit_start)
        flags = bit_band(flags, bit_bnot(cp_mask))
        if use_max_cp then
            flags = bit_bor(flags, bit_lshift(5, ef.num_combo_points_bit_start))
        end
    end
    return flags
end

function Data.Init(on_feed_updated_cb)
    on_external_update_cb = on_feed_updated_cb
    if not SpellCoda or not SpellCoda.CreateSpellsFeed then
        return false
    end

    build_aoe_fallback_table()

    local function overlay_cb(feed)
        if not feed:IsPaused() and on_external_update_cb then
            on_external_update_cb()
        end
    end

    heal_feed = SpellCoda:CreateSpellsFeed(INFO_SCHEMA, STATS_SCHEMA, overlay_cb)
    heal_feed:PrioritizeHeal()
    heal_feed:SetEvalFlags(build_eval_flags(heal_feed:GetEvalFlags(), false))
    heal_feed:Pause()

    dmg_feed = SpellCoda:CreateSpellsFeed(INFO_SCHEMA, STATS_SCHEMA, overlay_cb)
    dmg_feed:PrioritizeDamage()
    dmg_feed:SetEvalFlags(build_eval_flags(dmg_feed:GetEvalFlags(), false))
    dmg_feed:Pause()

    known_dirty = true
    return true
end

function Data.MarkKnownSpellsDirty()
    known_dirty = true
end

function Data.SetActiveFeed(prio_heal, is_visible)
    active_mode_prio_heal = prio_heal and true or false
    if not heal_feed or not dmg_feed then
        return
    end
    if not is_visible then
        heal_feed:Pause()
        dmg_feed:Pause()
        return
    end
    if active_mode_prio_heal then
        heal_feed:Resume()
        dmg_feed:Pause()
    else
        heal_feed:Pause()
        dmg_feed:Resume()
    end
end

function Data.SyncKnownSpells()
    if not SpellCoda or not SpellCoda.spells or not heal_feed or not dmg_feed then
        return
    end
    local spell_flags = SpellCoda.spell_flags
    local want_heal = {}
    local want_dmg = {}

    for spell_id, spell in pairs(SpellCoda.spells) do
        if type(spell) == "table" and not should_exclude_base_spell(spell, spell_flags) then
            if is_spell_known_by_player(spell_id, spell) then
                if is_heal_or_absorb(spell, spell_flags) or spell.healing_version then
                    want_heal[spell_id] = true
                end
                if not is_heal_or_absorb(spell, spell_flags) then
                    want_dmg[spell_id] = true
                end
            end
        end
    end

    for spell_id in pairs(heal_tracked) do
        if not want_heal[spell_id] then
            heal_feed:RemoveSpell(spell_id)
            heal_tracked[spell_id] = nil
        end
    end
    for spell_id in pairs(want_heal) do
        if not heal_tracked[spell_id] then
            heal_feed:AddSpell(spell_id)
            heal_tracked[spell_id] = true
        end
    end

    for spell_id in pairs(dmg_tracked) do
        if not want_dmg[spell_id] then
            dmg_feed:RemoveSpell(spell_id)
            dmg_tracked[spell_id] = nil
        end
    end
    for spell_id in pairs(want_dmg) do
        if not dmg_tracked[spell_id] then
            dmg_feed:AddSpell(spell_id)
            dmg_tracked[spell_id] = true
        end
    end

    known_dirty = false
end

function Data.BuildDataset(tab_id, aoe_targets, force_sync)
    local tab_def = ns.GetTabDef(tab_id)
    local target_n = ns.ClampTargets(aoe_targets)

    local dataset = {
        tab_def = tab_def,
        aoe_targets = target_n,
        series = {},
        total_points = 0,
        visible_points = 0,
        visible_free_points = 0,
    }

    if not SpellCoda or not heal_feed or not dmg_feed then
        return dataset
    end

    if known_dirty or force_sync then
        Data.SyncKnownSpells()
    end

    local feed = tab_def.prio_heal and heal_feed or dmg_feed
    feed:SetEvalFlags(build_eval_flags(feed:GetEvalFlags(), tab_def.use_max_combo_points))
    feed:Update()
    local entries = feed.spells

    local spell_flags = SpellCoda.spell_flags
    local comp_flags = SpellCoda.comp_flags
    local finishing_flags = bit_bor(spell_flags.finishing_move_dmg or 0, spell_flags.finishing_move_dur or 0)
    local series_by_base = {}

    for spell_id, entry in pairs(entries) do
        local spell = entry.spell
        local info = entry.info
        local stats = entry.stats

        if spell and info and stats then
            local matches_resource = (spell.power_type == tab_def.power_type)
            local is_heal = is_heal_or_absorb(spell, spell_flags)
            local matches_tab = (tab_def.prio_heal and is_heal) or ((not tab_def.prio_heal) and (not is_heal))

            if matches_resource and matches_tab then
                local cast_time = stats.cast_time
                if is_finite_positive(cast_time) then
                    local raw_expected, expected_st, is_aoe, eff_mult, eff_targets, max_targets, is_unbounded =
                        compute_scaled_expected(spell, info, stats, target_n, comp_flags)

                    if is_finite_positive(raw_expected) then
                        local cost = stats.cost or 0
                        local cost_actual = stats.cost_actual or cost
                        local is_free = (cost <= 0)

                        local base_id = spell.base_id or spell_id
                        local s = series_by_base[base_id]
                        if not s then
                            local name = ns.GetSpellNameSafe(spell_id) or ns.GetSpellNameSafe(base_id) or ("Spell " .. tostring(base_id))
                            s = {
                                base_id = base_id,
                                name = name,
                                icon = ns.GetSpellTextureSafe(spell_id) or ns.GetSpellTextureSafe(base_id),
                                points = {},
                                is_aoe = false,
                                hidden = ns.IsSpellHidden(tab_def.id, base_id),
                                overheal_pct = tab_def.supports_overheal and ns.GetOverhealPct(base_id) or 0,
                            }
                            series_by_base[base_id] = s
                        end

                        if is_aoe then
                            s.is_aoe = true
                        end

                        local pt = {
                            spell_id = spell_id,
                            base_id = base_id,
                            name = s.name,
                            icon = ns.GetSpellTextureSafe(spell_id) or s.icon,
                            rank = spell.rank or 0,
                            raw_expected = raw_expected,
                            expected = raw_expected,
                            expected_st = expected_st,
                            expected_direct_st = info.expected_direct_st or 0,
                            expected_ot_st = info.expected_ot_st or 0,
                            ot_duration = info.longest_ot_duration or 0,
                            cast_time = cast_time,
                            cost = cost,
                            cost_actual = cost_actual,
                            is_free = is_free,
                            overheal_pct = 0,
                            x = 0,
                            y = 0,
                            crit = stats.crit or 0,
                            is_aoe = is_aoe,
                            is_unbounded_aoe = is_unbounded,
                            aoe_mult = eff_mult,
                            aoe_targets_used = eff_targets,
                            aoe_max_targets = max_targets,
                            is_absorb = bit_band(spell.flags or 0, spell_flags.absorb or 0) ~= 0,
                            is_cd = bit_band(spell.flags or 0, spell_flags.cd or 0) ~= 0,
                            is_finisher = bit_band(spell.flags or 0, finishing_flags) ~= 0,
                            series = s,
                        }
                        s.points[#s.points + 1] = pt
                        dataset.total_points = dataset.total_points + 1
                        if not s.hidden then
                            dataset.visible_points = dataset.visible_points + 1
                            if is_free then
                                dataset.visible_free_points = dataset.visible_free_points + 1
                            end
                        end
                    end
                end
            end
        end
    end

    local series_list = dataset.series
    for _, s in pairs(series_by_base) do
        table.sort(s.points, function(a, b)
            if a.rank ~= b.rank then
                return a.rank < b.rank
            end
            return a.spell_id < b.spell_id
        end)
        if #s.points > 0 and s.points[#s.points].icon then
            s.icon = s.points[#s.points].icon
        end
        series_list[#series_list + 1] = s
    end

    table.sort(series_list, function(a, b)
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.base_id < b.base_id
    end)

    local palette = ns.PALETTE
    local palette_len = #palette
    for idx, s in ipairs(series_list) do
        s.color = palette[((idx - 1) % palette_len) + 1]
    end

    Data.ApplyOverhealAndScores(dataset, ns.GetManaWeight(tab_def.id))
    return dataset
end

-- Applies per-spell overhealing percentages (on healing tab) and recomputes
-- effective x/y values and weighted scores without re-running SpellCoda.
function Data.ApplyOverhealAndScores(dataset, mana_weight)
    if not dataset then return end
    local supports_oh = dataset.tab_def and dataset.tab_def.supports_overheal

    for _, s in ipairs(dataset.series) do
        local oh_pct = supports_oh and ns.GetOverhealPct(s.base_id) or 0
        s.overheal_pct = oh_pct
        local eff_factor = 1.0 - (oh_pct / 100.0)

        for _, pt in ipairs(s.points) do
            pt.overheal_pct = oh_pct
            pt.expected = pt.raw_expected * eff_factor
            pt.x = pt.expected / pt.cast_time
            pt.y = pt.is_free and math_huge or (pt.expected / pt.cost)
        end
    end

    Data.ComputeScores(dataset, mana_weight)
end

-- Computes normalized throughput/resource scores across currently visible points
-- using mana_weight in [0, 1] (0 = 100% HPS/DPS, 1 = 100% HPM/DPM/DPR/DPE).
function Data.ComputeScores(dataset, mana_weight)
    if not dataset then return end
    local w = tonumber(mana_weight)
    if not w or w ~= w then
        w = ns.GetManaWeight(dataset.tab_def and dataset.tab_def.id or "heal")
    end
    if w < 0 then w = 0 elseif w > 1 then w = 1 end
    local vw = 1.0 - w
    local eps = 1e-6

    local max_x = 0
    local max_y = 0
    local visible = {}

    for _, s in ipairs(dataset.series) do
        s.best_pt = nil
        s.has_top = false
        for _, pt in ipairs(s.points) do
            pt.norm_x = 0
            pt.norm_y = 0
            pt.score = 0
            pt.score_rel = 0
            pt.rank_order = nil
            pt.is_top = false
            if not s.hidden then
                if pt.x > max_x then max_x = pt.x end
                if (not pt.is_free) and pt.y > max_y then
                    max_y = pt.y
                end
                visible[#visible + 1] = pt
            end
        end
    end

    local min_score, max_score = math_huge, -math_huge
    local min_finite_score, max_finite_score = math_huge, -math_huge
    local top_finite = nil

    for _, pt in ipairs(visible) do
        local nx = (max_x > 0) and (pt.x / max_x) or 0
        local ny = pt.is_free and 1.0 or ((max_y > 0) and (pt.y / max_y) or 0)
        local score = vw * nx + w * ny

        pt.norm_x = nx
        pt.norm_y = ny
        pt.score = score

        if score < min_score then min_score = score end
        if score > max_score then max_score = score end

        if not pt.is_free then
            if score < min_finite_score then min_finite_score = score end
            if score > max_finite_score then
                max_finite_score = score
                top_finite = pt
            end
        end

        local s = pt.series
        if s and (not s.best_pt or score > s.best_pt.score + eps) then
            s.best_pt = pt
        end
    end

    table.sort(visible, function(a, b)
        if math.abs(a.score - b.score) > eps then
            return a.score > b.score
        end
        if math.abs(a.x - b.x) > eps then
            return a.x > b.x
        end
        return a.spell_id < b.spell_id
    end)

    local top_point = visible[1]
    local span = (max_score > min_score) and (max_score - min_score) or 0

    for rank_idx, pt in ipairs(visible) do
        pt.rank_order = rank_idx
        if span > eps then
            pt.score_rel = (pt.score - min_score) / span
        else
            pt.score_rel = 1.0
        end
        if top_point and math.abs(pt.score - top_point.score) <= eps then
            pt.is_top = true
            if pt.series then
                pt.series.has_top = true
            end
        end
    end

    dataset.mana_weight = w
    dataset.max_x = max_x
    dataset.max_y = max_y
    dataset.min_score = (min_score < math_huge) and min_score or 0
    dataset.max_score = (max_score > -math_huge) and max_score or 0
    dataset.min_finite_score = (min_finite_score < math_huge) and min_finite_score or 0
    dataset.max_finite_score = (max_finite_score > -math_huge) and max_finite_score or 0
    dataset.top_point = top_point
    dataset.top_finite_point = top_finite
end
