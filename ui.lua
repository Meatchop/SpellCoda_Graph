local _, ns = ...

local UI = {}
ns.UI = UI

local WHITE_TEX = "Interface\\Buttons\\WHITE8X8"
local MASK_CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"

local LEGEND_WIDTH_NORMAL = 216
local LEGEND_WIDTH_OVERHEAL = 266
local LEGEND_ROW_HEIGHT = 23

local main_frame = nil
local current_dataset = nil

local RESOURCE_BADGE_COLORS = {
    [0] = "|cFF66B8FF[Mana]|r",
    [1] = "|cFFFF6E5E[Rage]|r",
    [3] = "|cFFFFE055[Energy]|r",
}

local function make_pill_button(parent, label, width, height)
    local btn = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    btn:SetSize(width, height)
    if btn.SetBackdrop then
        btn:SetBackdrop({
            bgFile = WHITE_TEX,
            edgeFile = WHITE_TEX,
            edgeSize = 1,
        })
    end

    local text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("CENTER", btn, "CENTER", 0, 0)
    text:SetText(label)
    btn.label = text

    function btn:SetSelected(selected)
        self.is_selected = selected and true or false
        if self.SetBackdropColor then
            if self.is_selected then
                self:SetBackdropColor(0.20, 0.36, 0.56, 0.95)
                self:SetBackdropBorderColor(0.45, 0.72, 1.00, 1.0)
                self.label:SetTextColor(1.0, 1.0, 1.0)
            else
                self:SetBackdropColor(0.13, 0.14, 0.18, 0.90)
                self:SetBackdropBorderColor(0.28, 0.31, 0.38, 0.85)
                self.label:SetTextColor(0.75, 0.78, 0.84)
            end
        end
    end

    btn:SetScript("OnEnter", function(self)
        if not self.is_selected and self.SetBackdropColor then
            self:SetBackdropColor(0.18, 0.21, 0.28, 0.95)
            self:SetBackdropBorderColor(0.42, 0.48, 0.58, 0.95)
        end
        if self.tooltip_text then
            GameTooltip:SetOwner(self, "ANCHOR_TOP", 0, 4)
            GameTooltip:SetText(self.tooltip_text, 0.92, 0.94, 0.98, 1, true)
            GameTooltip:Show()
        end
    end)

    btn:SetScript("OnLeave", function(self)
        self:SetSelected(self.is_selected)
        if self.tooltip_text then
            GameTooltip:Hide()
        end
    end)

    btn:SetSelected(false)
    return btn
end

local function style_numeric_box(box, active_accent)
    if not box.SetBackdrop then return end
    if active_accent then
        box:SetBackdropColor(0.18, 0.13, 0.08, 0.96)
        box:SetBackdropBorderColor(0.95, 0.62, 0.24, 0.95)
        box:SetTextColor(1.0, 0.76, 0.36)
    else
        box:SetBackdropColor(0.10, 0.11, 0.15, 0.95)
        box:SetBackdropBorderColor(0.28, 0.32, 0.40, 0.90)
        box:SetTextColor(0.86, 0.90, 0.96)
    end
end

local function create_numeric_input(parent, width, height, max_letters)
    local box = CreateFrame("EditBox", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetSize(width, height)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(max_letters or 2)
    box:SetJustifyH("CENTER")
    box:SetFontObject(GameFontHighlightSmall)
    if box.SetBackdrop then
        box:SetBackdrop({
            bgFile = WHITE_TEX,
            edgeFile = WHITE_TEX,
            edgeSize = 1,
        })
    end
    style_numeric_box(box, false)

    box:SetScript("OnEditFocusGained", function(self)
        if self.SetBackdropBorderColor then
            self:SetBackdropBorderColor(0.45, 0.75, 1.0, 1.0)
        end
        self:HighlightText()
    end)

    return box
end

local function create_legend_row(parent, idx)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(LEGEND_ROW_HEIGHT)

    local hl = row:CreateTexture(nil, "BACKGROUND")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    hl:Hide()
    row.hl = hl

    local dot_bg = row:CreateTexture(nil, "ARTWORK", nil, 1)
    dot_bg:SetSize(10, 10)
    dot_bg:SetPoint("LEFT", row, "LEFT", 6, 0)
    dot_bg:SetTexture(WHITE_TEX)
    local mask_bg = row:CreateMaskTexture()
    mask_bg:SetTexture(MASK_CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask_bg:SetAllPoints(dot_bg)
    dot_bg:AddMaskTexture(mask_bg)
    dot_bg:SetVertexColor(0.05, 0.05, 0.07, 0.95)
    row.dot_bg = dot_bg

    local dot = row:CreateTexture(nil, "ARTWORK", nil, 2)
    dot:SetSize(8, 8)
    dot:SetPoint("CENTER", dot_bg, "CENTER", 0, 0)
    dot:SetTexture(WHITE_TEX)
    local mask = row:CreateMaskTexture()
    mask:SetTexture(MASK_CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(dot)
    dot:AddMaskTexture(mask)
    row.dot = dot

    local badge = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    badge:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    badge:SetJustifyH("RIGHT")
    local font_path = badge:GetFont()
    if font_path then
        badge:SetFont(font_path, 10, "")
    end
    row.badge = badge

    -- Per-spell overhealing % input (shown only on Healing tab)
    local oh_pct_sign = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    oh_pct_sign:SetPoint("RIGHT", badge, "LEFT", -6, 0)
    oh_pct_sign:SetText("%")
    oh_pct_sign:SetTextColor(0.55, 0.60, 0.68)
    if font_path then
        oh_pct_sign:SetFont(font_path, 10, "")
    end
    oh_pct_sign:Hide()
    row.oh_pct_sign = oh_pct_sign

    local oh_box = create_numeric_input(row, 28, 17, 2)
    oh_box:SetPoint("RIGHT", oh_pct_sign, "LEFT", -1, 0)
    oh_box:Hide()
    row.oh_box = oh_box

    local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    name:SetPoint("LEFT", dot_bg, "RIGHT", 6, 0)
    name:SetPoint("RIGHT", badge, "LEFT", -4, 0)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    row.name = name

    row.idx = idx
    return row
end

local function update_legend_highlight(frame, base_id)
    if not frame or not frame.legend_rows then return end
    for _, row in ipairs(frame.legend_rows) do
        if row:IsShown() and row.series then
            if base_id and row.series.base_id == base_id then
                row.hl:Show()
            else
                row.hl:Hide()
            end
        end
    end
end

local function format_legend_badge(s)
    if s.hidden then
        return tostring(#s.points)
    end
    local bp = s.best_pt
    if not bp then
        return tostring(#s.points)
    end
    local pct = math.floor((bp.score or 0) * 100 + 0.5)
    local aoe_mark = s.is_aoe and "*" or ""
    if bp.rank and bp.rank > 0 then
        return string.format("R%d %d%%%s", bp.rank, pct, aoe_mark)
    end
    return string.format("%d%%%s", pct, aoe_mark)
end

local function rebuild_legend(frame, dataset)
    local rows = frame.legend_rows
    local content = frame.legend_content
    local show_oh = dataset.tab_def and dataset.tab_def.supports_overheal and true or false

    -- Adjust legend width cleanly for OH% column on Healing tab
    local desired_w = show_oh and LEGEND_WIDTH_OVERHEAL or LEGEND_WIDTH_NORMAL
    if frame.legend_panel:GetWidth() ~= desired_w then
        frame.legend_panel:SetWidth(desired_w)
        content:SetWidth(desired_w - 28)
    end

    if show_oh then
        frame.legend_hint:SetText("Click spell to toggle  |  OH% = overheal")
        if frame.oh_reset_btn then frame.oh_reset_btn:Show() end
    else
        frame.legend_hint:SetText("Click to toggle  |  * = AoE")
        if frame.oh_reset_btn then frame.oh_reset_btn:Hide() end
    end

    local count_series = #dataset.series
    for i = 1, count_series do
        local s = dataset.series[i]
        local row = rows[i]
        if not row then
            row = create_legend_row(content, i)

            local function apply_oh_value(box, pct, normalize_text)
                if not row.series or not current_dataset then return end
                local prev = ns.GetOverhealPct(row.series.base_id)
                if normalize_text then
                    box:SetText(tostring(pct))
                end
                style_numeric_box(box, pct > 0)
                if box:HasFocus() and box.SetBackdropBorderColor then
                    box:SetBackdropBorderColor(0.45, 0.75, 1.0, 1.0)
                end
                if pct ~= prev then
                    ns.SetOverhealPct(row.series.base_id, pct)
                    ns.Data.ApplyOverhealAndScores(current_dataset, ns.GetManaWeight(current_dataset.tab_def.id))
                    rebuild_legend(frame, current_dataset)
                    frame.plot:Render(current_dataset)
                    UI.UpdateStatusBar()
                end
            end

            local function commit_oh_box(box)
                if not row.series or not current_dataset then return end
                local raw = tonumber(box:GetText())
                local pct = ns.ClampOverheal(raw or 0)
                apply_oh_value(box, pct, true)
            end

            row.oh_box:SetScript("OnTextChanged", function(self, userInput)
                if not userInput or not row.series or not current_dataset then return end
                local txt = self:GetText()
                if txt == "" then
                    apply_oh_value(self, 0, false)
                    return
                end
                local raw = tonumber(txt)
                if raw then
                    apply_oh_value(self, ns.ClampOverheal(raw), false)
                end
            end)
            row.oh_box:SetScript("OnEnterPressed", function(self)
                commit_oh_box(self)
                self:ClearFocus()
            end)
            row.oh_box:SetScript("OnEscapePressed", function(self)
                if row.series then
                    local cur = ns.GetOverhealPct(row.series.base_id)
                    self:SetText(tostring(cur))
                    style_numeric_box(self, cur > 0)
                end
                self:ClearFocus()
            end)
            row.oh_box:SetScript("OnEditFocusLost", function(self)
                commit_oh_box(self)
            end)
            row.oh_box:SetScript("OnEnter", function(self)
                if not row.series then return end
                local def_oh = ns.GetDefaultOverhealPct(row.series.base_id)
                GameTooltip:SetOwner(self, "ANCHOR_LEFT", -6, 0)
                GameTooltip:ClearLines()
                GameTooltip:AddLine("Expected Overhealing %", 1.0, 0.76, 0.36)
                GameTooltip:AddLine(
                    string.format("Devalue %s by its expected overhealing (0-99%%). Reduces both effective HPS and HPM.", row.series.name),
                    0.85, 0.88, 0.94, true
                )
                if def_oh > 0 then
                    GameTooltip:AddLine(string.format("DoubleZug default: %d%%", def_oh), 0.65, 0.85, 0.98)
                end
                GameTooltip:Show()
            end)
            row.oh_box:SetScript("OnLeave", function()
                GameTooltip:Hide()
            end)

            row:SetScript("OnClick", function(self)
                if not self.series or not current_dataset then return end
                local tid = current_dataset.tab_def.id
                local new_hidden = not self.series.hidden
                self.series.hidden = new_hidden
                ns.SetSpellHidden(tid, self.series.base_id, new_hidden)

                local vis, vis_free = 0, 0
                for _, ser in ipairs(current_dataset.series) do
                    if not ser.hidden then
                        for _, pt in ipairs(ser.points) do
                            vis = vis + 1
                            if pt.is_free then
                                vis_free = vis_free + 1
                            end
                        end
                    end
                end
                current_dataset.visible_points = vis
                current_dataset.visible_free_points = vis_free
                ns.Data.ComputeScores(current_dataset, ns.GetManaWeight(tid))

                if new_hidden and frame.plot.highlighted_base_id == self.series.base_id then
                    frame.plot:SetHighlightBaseID(nil)
                end
                rebuild_legend(frame, current_dataset)
                frame.plot:Render(current_dataset)
                UI.UpdateStatusBar()
            end)

            row:SetScript("OnEnter", function(self)
                if not self.series then return end
                self.hl:Show()
                if not self.series.hidden then
                    frame.plot:SetHighlightBaseID(self.series.base_id)
                end
                GameTooltip:SetOwner(self, "ANCHOR_LEFT", -6, 0)
                GameTooltip:ClearLines()
                local c = self.series.color
                local icon_prefix = self.series.icon and ("|T" .. tostring(self.series.icon) .. ":16:16:0:0|t ") or ""
                GameTooltip:AddLine(icon_prefix .. self.series.name, c[1], c[2], c[3])
                local rank_cnt = #self.series.points
                local rank_word = rank_cnt == 1 and "rank" or "ranks"
                local status = self.series.hidden and "|cFFFF6666Hidden|r" or "|cFF66EE88Visible|r"
                GameTooltip:AddDoubleLine(string.format("%d known %s", rank_cnt, rank_word), status, 0.78, 0.78, 0.82, 1, 1, 1)
                if (not self.series.hidden) and self.series.best_pt then
                    local bp = self.series.best_pt
                    local r_str = (bp.rank and bp.rank > 0) and ("Rank " .. bp.rank) or "Best"
                    GameTooltip:AddDoubleLine(
                        "Best at current ratio:",
                        string.format("%s (%.1f%%)", r_str, (bp.score or 0) * 100),
                        0.76, 0.78, 0.84, 1.0, 0.88, 0.38
                    )
                end
                if show_oh and (self.series.overheal_pct or 0) > 0 then
                    GameTooltip:AddDoubleLine(
                        "Overhealing:",
                        string.format("%d%%", self.series.overheal_pct),
                        0.76, 0.78, 0.84, 1.0, 0.74, 0.34
                    )
                end
                if self.series.is_aoe then
                    GameTooltip:AddLine("Multi-target / AoE spell", 0.65, 0.90, 0.65)
                end
                GameTooltip:AddLine("Click to toggle on chart", 0.60, 0.64, 0.72)
                GameTooltip:Show()
            end)

            row:SetScript("OnLeave", function(self)
                self.hl:Hide()
                GameTooltip:Hide()
                frame.plot:SetHighlightBaseID(nil)
            end)

            rows[i] = row
        end

        row.series = s
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((i - 1) * LEGEND_ROW_HEIGHT))
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -((i - 1) * LEGEND_ROW_HEIGHT))

        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", row.dot_bg, "RIGHT", 6, 0)
        if show_oh then
            local oh = s.overheal_pct or 0
            row.oh_box:Show()
            row.oh_pct_sign:Show()
            if not row.oh_box:HasFocus() then
                row.oh_box:SetText(tostring(oh))
                style_numeric_box(row.oh_box, oh > 0)
            end
            row.name:SetPoint("RIGHT", row.oh_box, "LEFT", -4, 0)
        else
            row.oh_box:Hide()
            row.oh_pct_sign:Hide()
            row.name:SetPoint("RIGHT", row.badge, "LEFT", -4, 0)
        end

        local c = s.color
        if s.hidden then
            row.dot:SetVertexColor(c[1] * 0.35, c[2] * 0.35, c[3] * 0.35, 0.55)
            row.name:SetTextColor(0.45, 0.47, 0.52)
            row.badge:SetTextColor(0.38, 0.40, 0.45)
        else
            row.dot:SetVertexColor(c[1], c[2], c[3], 1.0)
            row.name:SetTextColor(c[1], c[2], c[3])
            if s.has_top then
                row.badge:SetTextColor(1.0, 0.88, 0.35)
            else
                row.badge:SetTextColor(0.74, 0.78, 0.86)
            end
        end

        row.name:SetText(s.name)
        row.badge:SetText(format_legend_badge(s))
        row.hl:Hide()
        row:Show()
    end

    for i = count_series + 1, #rows do
        rows[i].series = nil
        rows[i]:Hide()
    end

    local total_h = math.max(1, count_series * LEGEND_ROW_HEIGHT)
    content:SetHeight(total_h)
end

local function update_tab_buttons(frame)
    local active_tab = ns.db.active_tab
    for _, btn in ipairs(frame.tab_buttons) do
        btn:SetSelected(btn.tab_id == active_tab)
    end
end

local function update_targets_box(frame)
    if not frame or not frame.targets_box then return end
    if not frame.targets_box:HasFocus() then
        frame.targets_box:SetText(tostring(ns.ClampTargets(ns.db.aoe_targets)))
        style_numeric_box(frame.targets_box, false)
    end
end

function UI.UpdateStatusBar()
    if not main_frame or not current_dataset then return end
    local visible_spells = 0
    for _, s in ipairs(current_dataset.series) do
        if not s.hidden and #s.points > 0 then
            visible_spells = visible_spells + 1
        end
    end

    local t_n = current_dataset.aoe_targets or 2
    local aoe_str = "Targets: " .. tostring(t_n)

    local parts = {}
    if current_dataset.top_point then
        local tp = current_dataset.top_point
        local r_str = (tp.rank and tp.rank > 0) and (" R" .. tp.rank) or ""
        parts[#parts + 1] = string.format("|cFFFFD95ABest: %s%s (%.0f%%)|r", tp.name, r_str, (tp.score or 0) * 100)
    end

    local rank_word = current_dataset.visible_points == 1 and "rank" or "ranks"
    local spell_word = visible_spells == 1 and "spell" or "spells"
    parts[#parts + 1] = string.format("%d %s / %d %s", current_dataset.visible_points, rank_word, visible_spells, spell_word)
    parts[#parts + 1] = aoe_str

    if current_dataset.visible_free_points > 0 then
        parts[#parts + 1] = string.format("%d free", current_dataset.visible_free_points)
    end

    main_frame.status_text:SetText(table.concat(parts, "   |   "))
end

function UI.Refresh(force_sync)
    if not main_frame or not main_frame:IsShown() then
        return
    end
    local tab_def = ns.GetTabDef(ns.db.active_tab)
    ns.db.active_tab = tab_def.id

    ns.Data.SetActiveFeed(tab_def.prio_heal, true)
    current_dataset = ns.Data.BuildDataset(tab_def.id, ns.db.aoe_targets, force_sync)

    main_frame.res_badge:SetText(RESOURCE_BADGE_COLORS[tab_def.power_type] or ("[" .. tab_def.resource_name .. "]"))
    update_tab_buttons(main_frame)
    update_targets_box(main_frame)
    rebuild_legend(main_frame, current_dataset)
    main_frame.plot:Render(current_dataset)
    UI.UpdateStatusBar()
end

function UI.Create()
    if main_frame then
        return main_frame
    end

    local frame = CreateFrame("Frame", "SpellCodaGraphFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetSize(ns.db.width or 800, ns.db.height or 540)
    frame:SetFrameStrata("MEDIUM")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(640, 420, 1250, 880)
    elseif frame.SetMinResize then
        frame:SetMinResize(640, 420)
        frame:SetMaxResize(1250, 880)
    end

    if ns.db.point then
        frame:SetPoint(ns.db.point[1], UIParent, ns.db.point[2], ns.db.point[3], ns.db.point[4])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    end

    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = WHITE_TEX,
            edgeFile = WHITE_TEX,
            edgeSize = 1,
        })
        frame:SetBackdropColor(0.09, 0.10, 0.13, 0.96)
        frame:SetBackdropBorderColor(0.35, 0.40, 0.50, 0.95)
    end

    if UISpecialFrames then
        table.insert(UISpecialFrames, "SpellCodaGraphFrame")
    end

    -- Title bar (drag handle)
    local title_bar = CreateFrame("Frame", nil, frame)
    title_bar:SetHeight(30)
    title_bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    title_bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    title_bar:EnableMouse(true)
    title_bar:RegisterForDrag("LeftButton")
    title_bar:SetScript("OnDragStart", function() frame:StartMoving() end)
    title_bar:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local p, _, rp, x, y = frame:GetPoint()
        ns.db.point = { p, rp, x, y }
    end)

    local title_bg = title_bar:CreateTexture(nil, "BACKGROUND")
    title_bg:SetAllPoints()
    title_bg:SetColorTexture(0.13, 0.15, 0.20, 1.0)

    local title_sep = title_bar:CreateTexture(nil, "ARTWORK")
    title_sep:SetHeight(1)
    title_sep:SetPoint("BOTTOMLEFT", title_bar, "BOTTOMLEFT", 0, 0)
    title_sep:SetPoint("BOTTOMRIGHT", title_bar, "BOTTOMRIGHT", 0, 0)
    title_sep:SetColorTexture(0.28, 0.33, 0.42, 0.9)

    local icon = title_bar:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", title_bar, "LEFT", 10, 0)
    icon:SetTexture(ns.ICON_TEXTURE)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local title_text = title_bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title_text:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title_text:SetText("SpellCoda Graph")
    title_text:SetTextColor(0.95, 0.85, 0.45)

    local res_badge = title_bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    res_badge:SetPoint("LEFT", title_text, "RIGHT", 8, 0)
    frame.res_badge = res_badge

    local close_btn = CreateFrame("Button", nil, title_bar, "UIPanelCloseButton")
    close_btn:SetPoint("RIGHT", title_bar, "RIGHT", 2, 0)
    close_btn:SetScript("OnClick", function() frame:Hide() end)

    -- Toolbar row
    local toolbar = CreateFrame("Frame", nil, frame)
    toolbar:SetHeight(32)
    toolbar:SetPoint("TOPLEFT", title_bar, "BOTTOMLEFT", 10, -6)
    toolbar:SetPoint("TOPRIGHT", title_bar, "BOTTOMRIGHT", -10, -6)

    -- Dynamic tabs for this class (Mana Healing/Damage + Rage/Energy on relevant classes)
    frame.tab_buttons = {}
    local class_tabs = ns.GetClassTabs()
    local prev_tab_btn = nil
    for _, tab_def in ipairs(class_tabs) do
        local btn = make_pill_button(toolbar, tab_def.label, 76, 24)
        btn.tab_id = tab_def.id
        btn.tooltip_text = tab_def.x_label .. " vs " .. tab_def.y_label
        if not prev_tab_btn then
            btn:SetPoint("LEFT", toolbar, "LEFT", 0, 0)
        else
            btn:SetPoint("LEFT", prev_tab_btn, "RIGHT", 5, 0)
        end
        btn:SetScript("OnClick", function()
            if ns.db.active_tab ~= tab_def.id then
                ns.db.active_tab = tab_def.id
                frame.plot:SetHighlightBaseID(nil)
                UI.Refresh(false)
            end
        end)
        frame.tab_buttons[#frame.tab_buttons + 1] = btn
        prev_tab_btn = btn
    end

    -- Refresh button on far right of toolbar
    local refresh_btn = make_pill_button(toolbar, "Refresh", 64, 24)
    refresh_btn:SetPoint("RIGHT", toolbar, "RIGHT", 0, 0)
    refresh_btn.tooltip_text = "Recalculate all known spells from SpellCoda."
    refresh_btn:SetScript("OnClick", function()
        UI.Refresh(true)
    end)

    -- Numeric AoE Targets EditBox to the left of Refresh
    local targets_box = create_numeric_input(toolbar, 40, 24, 2)
    targets_box:SetPoint("RIGHT", refresh_btn, "LEFT", -10, 0)
    targets_box:SetText(tostring(ns.ClampTargets(ns.db.aoe_targets)))
    frame.targets_box = targets_box

    local function commit_targets(box)
        local n = ns.ClampTargets(box:GetText())
        box:SetText(tostring(n))
        style_numeric_box(box, false)
        if ns.db.aoe_targets ~= n then
            ns.db.aoe_targets = n
            UI.Refresh(false)
        end
    end

    targets_box:SetScript("OnEnterPressed", function(self)
        commit_targets(self)
        self:ClearFocus()
    end)
    targets_box:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(ns.ClampTargets(ns.db.aoe_targets)))
        style_numeric_box(self, false)
        self:ClearFocus()
    end)
    targets_box:SetScript("OnEditFocusLost", function(self)
        commit_targets(self)
    end)
    targets_box:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP", 0, 4)
        GameTooltip:SetText("Number of AoE targets (1-99). Bounded spells like Chain Heal or Prayer of Healing cap at their max targets.", 0.92, 0.94, 0.98, 1, true)
        GameTooltip:Show()
    end)
    targets_box:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    local targets_label = toolbar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    targets_label:SetPoint("RIGHT", targets_box, "LEFT", -6, 0)
    targets_label:SetText("AoE Targets:")
    targets_label:SetTextColor(0.75, 0.80, 0.88)

    -- Bottom status bar
    local status_bar = CreateFrame("Frame", nil, frame)
    status_bar:SetHeight(22)
    status_bar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 10, 4)
    status_bar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -24, 4)

    local status_text = status_bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status_text:SetPoint("LEFT", status_bar, "LEFT", 0, 0)
    status_text:SetTextColor(0.62, 0.67, 0.75)
    frame.status_text = status_text

    -- Legend sidebar (right side)
    local legend_panel = CreateFrame("Frame", nil, frame, BackdropTemplateMixin and "BackdropTemplate" or nil)
    legend_panel:SetWidth(LEGEND_WIDTH_NORMAL)
    legend_panel:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, -6)
    legend_panel:SetPoint("BOTTOMRIGHT", status_bar, "TOPRIGHT", 14, 4)
    if legend_panel.SetBackdrop then
        legend_panel:SetBackdrop({
            bgFile = WHITE_TEX,
            edgeFile = WHITE_TEX,
            edgeSize = 1,
        })
        legend_panel:SetBackdropColor(0.06, 0.07, 0.09, 0.94)
        legend_panel:SetBackdropBorderColor(0.26, 0.30, 0.38, 0.85)
    end
    frame.legend_panel = legend_panel

    local legend_header = CreateFrame("Frame", nil, legend_panel)
    legend_header:SetHeight(24)
    legend_header:SetPoint("TOPLEFT", legend_panel, "TOPLEFT", 1, -1)
    legend_header:SetPoint("TOPRIGHT", legend_panel, "TOPRIGHT", -1, -1)

    local lh_bg = legend_header:CreateTexture(nil, "BACKGROUND")
    lh_bg:SetAllPoints()
    lh_bg:SetColorTexture(0.11, 0.13, 0.17, 1.0)

    local lh_title = legend_header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lh_title:SetPoint("LEFT", legend_header, "LEFT", 8, 0)
    lh_title:SetText("Spells")
    lh_title:SetTextColor(0.88, 0.90, 0.95)

    local none_btn = make_pill_button(legend_header, "None", 38, 18)
    none_btn:SetPoint("RIGHT", legend_header, "RIGHT", -5, 0)
    none_btn:SetScript("OnClick", function()
        if not current_dataset then return end
        local tid = current_dataset.tab_def.id
        for _, s in ipairs(current_dataset.series) do
            s.hidden = true
            ns.SetSpellHidden(tid, s.base_id, true)
        end
        current_dataset.visible_points = 0
        current_dataset.visible_free_points = 0
        ns.Data.ComputeScores(current_dataset, ns.GetManaWeight(tid))
        frame.plot:SetHighlightBaseID(nil)
        rebuild_legend(frame, current_dataset)
        frame.plot:Render(current_dataset)
        UI.UpdateStatusBar()
    end)

    local all_btn = make_pill_button(legend_header, "All", 30, 18)
    all_btn:SetPoint("RIGHT", none_btn, "LEFT", -3, 0)
    all_btn:SetScript("OnClick", function()
        if not current_dataset then return end
        local tid = current_dataset.tab_def.id
        local vis, vis_free = 0, 0
        for _, s in ipairs(current_dataset.series) do
            s.hidden = false
            ns.SetSpellHidden(tid, s.base_id, false)
            for _, pt in ipairs(s.points) do
                vis = vis + 1
                if pt.is_free then vis_free = vis_free + 1 end
            end
        end
        current_dataset.visible_points = vis
        current_dataset.visible_free_points = vis_free
        ns.Data.ComputeScores(current_dataset, ns.GetManaWeight(tid))
        rebuild_legend(frame, current_dataset)
        frame.plot:Render(current_dataset)
        UI.UpdateStatusBar()
    end)

    local oh_reset_btn = make_pill_button(legend_header, "Reset OH", 60, 18)
    oh_reset_btn:SetPoint("RIGHT", all_btn, "LEFT", -3, 0)
    oh_reset_btn.tooltip_text = "Left-click: Reset all overhealing % to DoubleZug defaults.\nShift-click: Set all spells to 0% overhealing."
    oh_reset_btn:SetScript("OnClick", function()
        if not current_dataset then return end
        for _, r in ipairs(frame.legend_rows) do
            if r.oh_box and r.oh_box:HasFocus() then
                r.oh_box:ClearFocus()
            end
        end
        if IsShiftKeyDown and IsShiftKeyDown() then
            for _, s in ipairs(current_dataset.series) do
                ns.SetOverhealPct(s.base_id, 0)
            end
        else
            ns.ResetAllOverhealToDefaults()
        end
        ns.Data.ApplyOverhealAndScores(current_dataset, ns.GetManaWeight(current_dataset.tab_def.id))
        rebuild_legend(frame, current_dataset)
        frame.plot:Render(current_dataset)
        UI.UpdateStatusBar()
    end)
    oh_reset_btn:Hide()
    frame.oh_reset_btn = oh_reset_btn

    local legend_hint = legend_panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    legend_hint:SetPoint("BOTTOMLEFT", legend_panel, "BOTTOMLEFT", 8, 5)
    legend_hint:SetPoint("BOTTOMRIGHT", legend_panel, "BOTTOMRIGHT", -8, 5)
    legend_hint:SetJustifyH("LEFT")
    legend_hint:SetText("Click to toggle  |  * = AoE")
    frame.legend_hint = legend_hint

    local scroll = CreateFrame("ScrollFrame", "SpellCodaGraphLegendScroll", legend_panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", legend_header, "BOTTOMLEFT", 2, -2)
    scroll:SetPoint("BOTTOMRIGHT", legend_panel, "BOTTOMRIGHT", -24, 20)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetWidth(LEGEND_WIDTH_NORMAL - 28)
    content:SetHeight(1)
    scroll:SetScrollChild(content)
    frame.legend_content = content
    frame.legend_rows = {}

    -- Plot widget (left side, includes live priority slider)
    local plot = ns.Plot.Create(
        frame,
        function(hovered_base_id)
            update_legend_highlight(frame, hovered_base_id)
        end,
        function()
            if current_dataset then
                rebuild_legend(frame, current_dataset)
                UI.UpdateStatusBar()
            end
        end
    )
    plot:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -6)
    plot:SetPoint("BOTTOMRIGHT", legend_panel, "BOTTOMLEFT", -8, 0)
    frame.plot = plot

    -- Resize grip (bottom-right)
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        ns.db.width = math.floor(frame:GetWidth() + 0.5)
        ns.db.height = math.floor(frame:GetHeight() + 0.5)
        if current_dataset then
            frame.plot:Render(current_dataset)
        end
    end)

    frame:SetScript("OnShow", function()
        UI.Refresh(false)
    end)

    frame:SetScript("OnHide", function()
        ns.Data.SetActiveFeed(true, false)
        GameTooltip:Hide()
    end)

    frame:Hide()
    main_frame = frame
    return frame
end

function UI.Toggle()
    local frame = UI.Create()
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
    end
end

function UI.IsShown()
    return main_frame ~= nil and main_frame:IsShown()
end
