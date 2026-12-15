local ADDON_NAME, ns = ...

local initialized = false
local refresh_pending = false
local force_sync_pending = false
local is_refreshing = false

local function schedule_refresh(force_sync)
    if force_sync then
        force_sync_pending = true
        ns.Data.MarkKnownSpellsDirty()
    end
    if not ns.UI.IsShown() then
        return
    end
    if is_refreshing or refresh_pending then
        return
    end
    refresh_pending = true
    C_Timer.After(0.15, function()
        refresh_pending = false
        if not ns.UI.IsShown() then
            return
        end
        local do_sync = force_sync_pending
        force_sync_pending = false
        is_refreshing = true
        local ok, err = pcall(ns.UI.Refresh, do_sync)
        is_refreshing = false
        if not ok and geterrorhandler then
            geterrorhandler()(err)
        end
    end)
end

local function fix_minimap_button(lib_icon, name)
    local button = lib_icon:GetMinimapButton(name)
    if not button then return end

    local is_forever = false
    if SpellCoda and SpellCoda.__internals then
        local sc = SpellCoda.__internals
        if sc.utils and sc.utils.client_matches and sc.client_flags and sc.client_flags.forever then
            is_forever = sc.utils.client_matches(sc.client_flags.forever)
        end
    end

    if is_forever then
        for _, region in ipairs({ button:GetRegions() }) do
            if region:IsObjectType("Texture") then
                local layer = region:GetDrawLayer()
                if layer == "OVERLAY" then
                    region:SetSize(50, 50)
                    region:ClearAllPoints()
                    region:SetPoint("TOPLEFT", button, "TOPLEFT")
                elseif layer == "BACKGROUND" then
                    region:SetSize(24, 24)
                    region:ClearAllPoints()
                    region:SetPoint("CENTER", button, "CENTER")
                end
            end
        end
        if button.icon then
            button.icon:SetSize(18, 18)
            button.icon:ClearAllPoints()
            button.icon:SetPoint("CENTER", button, "CENTER")
        end
    end

    if button.icon and button.CreateMaskTexture then
        local mask = button:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(button.icon)
        button.icon:AddMaskTexture(mask)
    end
end

local function setup_minimap_button()
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    local lib_icon = ldb and LibStub("LibDBIcon-1.0", true)
    if not ldb or not lib_icon then
        return
    end

    local launcher = ldb:NewDataObject(ADDON_NAME, {
        type = "launcher",
        text = "SpellCoda Graph",
        icon = ns.ICON_TEXTURE,
        OnClick = function(_, button)
            if button == "RightButton" then
                if ns.UI.IsShown() then
                    ns.UI.Refresh(true)
                else
                    ns.UI.Toggle()
                end
            else
                ns.UI.Toggle()
            end
        end,
        OnTooltipShow = function(tooltip)
            tooltip:AddLine("SpellCoda Graph", 0.95, 0.85, 0.45)
            tooltip:AddLine("HPS/HPM & DPS/DPM spell efficiency plot", 0.80, 0.84, 0.90)
            tooltip:AddLine(" ")
            tooltip:AddLine("|cFFFFFFFFLeft-click:|r Toggle graph window", 0.72, 0.78, 0.86)
            tooltip:AddLine("|cFFFFFFFFRight-click:|r Force refresh", 0.72, 0.78, 0.86)
        end,
    })

    lib_icon:Register(ADDON_NAME, launcher, ns.db.minimap)
    fix_minimap_button(lib_icon, ADDON_NAME)
end

local function register_slash_commands()
    SLASH_SPELLCODAGRAPH1 = "/scgraph"
    SLASH_SPELLCODAGRAPH2 = "/scg"
    SlashCmdList["SPELLCODAGRAPH"] = function(msg)
        local cmd = strtrim(msg or ""):lower()
        if cmd == "heal" or cmd == "healing" then
            ns.db.active_tab = "heal"
            if not ns.UI.IsShown() then
                ns.UI.Toggle()
            else
                ns.UI.Refresh(false)
            end
        elseif cmd == "dmg" or cmd == "damage" then
            ns.db.active_tab = "damage"
            if not ns.UI.IsShown() then
                ns.UI.Toggle()
            else
                ns.UI.Refresh(false)
            end
        elseif cmd == "rage" then
            ns.db.active_tab = "rage"
            if not ns.UI.IsShown() then
                ns.UI.Toggle()
            else
                ns.UI.Refresh(false)
            end
        elseif cmd == "energy" then
            ns.db.active_tab = "energy"
            if not ns.UI.IsShown() then
                ns.UI.Toggle()
            else
                ns.UI.Refresh(false)
            end
        elseif cmd == "refresh" then
            if ns.UI.IsShown() then
                ns.UI.Refresh(true)
            end
        elseif cmd == "reset" then
            ns.db.point = nil
            ns.db.width = ns.DEFAULTS.width
            ns.db.height = ns.DEFAULTS.height
            local f = ns.UI.Create()
            f:ClearAllPoints()
            f:SetSize(ns.db.width, ns.db.height)
            f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
            if f:IsShown() then
                ns.UI.Refresh(false)
            end
        else
            ns.UI.Toggle()
        end
    end
end

local function bootstrap()
    if initialized then
        return
    end
    initialized = true

    if not SpellCoda then
        print("|cFFFF5555SpellCoda Graph:|r SpellCoda addon not found.")
        return
    end

    ns.BuildDefaultOverhealTable()

    ns.Data.Init(function()
        schedule_refresh(false)
    end)

    setup_minimap_button()
    register_slash_commands()
end

-- WoW Forever (retail-engine) Addon Compartment integration
function SpellCodaGraph_OnAddonCompartmentClick(_, buttonName)
    if buttonName == "RightButton" then
        if ns.UI.IsShown() then
            ns.UI.Refresh(true)
        else
            ns.UI.Toggle()
        end
    else
        ns.UI.Toggle()
    end
end

function SpellCodaGraph_OnAddonCompartmentEnter(_, menuButtonFrame)
    GameTooltip:SetOwner(menuButtonFrame, "ANCHOR_LEFT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("SpellCoda Graph", 0.95, 0.85, 0.45)
    GameTooltip:AddLine("HPS/HPM & DPS/DPM spell efficiency plot", 0.80, 0.84, 0.90)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("|cFFFFFFFFLeft-click:|r Toggle graph window", 0.72, 0.78, 0.86)
    GameTooltip:AddLine("|cFFFFFFFFRight-click:|r Force refresh", 0.72, 0.78, 0.86)
    GameTooltip:Show()
end

function SpellCodaGraph_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end

local function is_secret(val)
    return issecretvalue and issecretvalue(val)
end

local function register_event_safe(frame, event_name)
    pcall(frame.RegisterEvent, frame, event_name)
end

local event_frame = CreateFrame("Frame")
for _, ev in ipairs({
    "ADDON_LOADED",
    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
    "SPELLS_CHANGED",
    "LEARNED_SPELL_IN_SKILL_LINE",
    "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_TALENT_UPDATE",
    "CHARACTER_POINTS_CHANGED",
    "TRAIT_NODE_CHANGED",
    "TRAIT_CONFIG_UPDATED",
    "ADDON_RESTRICTION_STATE_CHANGED",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_TARGET_CHANGED",
    "UPDATE_SHAPESHIFT_FORM",
    "UNIT_AURA",
}) do
    register_event_safe(event_frame, ev)
end

event_frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if not is_secret(arg1) and arg1 == ADDON_NAME then
            ns.InitDB()
        end
    elseif event == "PLAYER_LOGIN" then
        bootstrap()
    elseif event == "PLAYER_ENTERING_WORLD" then
        bootstrap()
        ns.Data.MarkKnownSpellsDirty()
        schedule_refresh(true)
    elseif event == "SPELLS_CHANGED" or event == "LEARNED_SPELL_IN_SKILL_LINE" then
        schedule_refresh(true)
    elseif event == "PLAYER_EQUIPMENT_CHANGED"
        or event == "PLAYER_TALENT_UPDATE"
        or event == "CHARACTER_POINTS_CHANGED"
        or event == "TRAIT_NODE_CHANGED"
        or event == "TRAIT_CONFIG_UPDATED"
        or event == "ADDON_RESTRICTION_STATE_CHANGED"
        or event == "PLAYER_REGEN_ENABLED"
        or event == "PLAYER_TARGET_CHANGED"
        or event == "UPDATE_SHAPESHIFT_FORM"
    then
        schedule_refresh(false)
    elseif event == "UNIT_AURA" then
        if not is_secret(arg1) and (arg1 == "player" or arg1 == "target") then
            schedule_refresh(false)
        end
    end
end)
