local _, ns = ...

local Plot = {}
ns.Plot = Plot

local math_min = math.min
local math_max = math.max
local math_floor = math.floor
local math_ceil = math.ceil
local math_abs = math.abs
local math_log10 = math.log10 or function(x) return math.log(x) / math.log(10) end
local math_huge = math.huge

local MASK_CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local WHITE_TEX = "Interface\\Buttons\\WHITE8X8"

local SLIDER_BAR_HEIGHT = 34
local MARGIN_LEFT = 84
local MARGIN_RIGHT = 22
local MARGIN_TOP = SLIDER_BAR_HEIGHT + 10
local MARGIN_BOTTOM = 42
local FREE_STRIP_HEIGHT = 28

local function nice_step(rough_step)
    if rough_step <= 0 or rough_step ~= rough_step then
        return 1
    end
    local exp = math_floor(math_log10(rough_step))
    local pow10 = 10 ^ exp
    local frac = rough_step / pow10
    local nice
    if frac <= 1.0 then
        nice = 1
    elseif frac <= 2.0 then
        nice = 2
    elseif frac <= 2.5 then
        nice = 2.5
    elseif frac <= 5.0 then
        nice = 5
    else
        nice = 10
    end
    return nice * pow10
end

local function compute_axis_scale(min_v, max_v, target_ticks)
    if not min_v or not max_v or min_v > max_v then
        return 0, 10, { 0, 2, 4, 6, 8, 10 }, 2
    end

    local span = max_v - min_v
    local lo, hi
    if span <= 1e-6 then
        if max_v <= 0 then
            lo, hi = 0, 10
        else
            lo = math_max(0, min_v * 0.8)
            hi = max_v * 1.2
            if hi - lo <= 1e-6 then
                hi = lo + 1
            end
        end
    else
        local pad = span * 0.08
        lo = math_max(0, min_v - pad)
        hi = max_v + pad
    end

    local step = nice_step((hi - lo) / math_max(2, target_ticks or 5))
    local ticks = {}
    local first = math_ceil((lo - step * 1e-6) / step) * step
    if first < lo - step * 1e-6 then
        first = first + step
    end

    local val = first
    local guard = 0
    while val <= hi + step * 1e-6 and guard < 30 do
        if math_abs(val) < step * 1e-6 then
            val = 0
        end
        ticks[#ticks + 1] = val
        val = val + step
        guard = guard + 1
    end

    if #ticks < 2 then
        ticks = { lo, (lo + hi) * 0.5, hi }
    end

    return lo, hi, ticks, step
end

local function format_tick(val, step)
    if math_abs(val) >= 10000 then
        return string.format("%.1fk", val / 1000)
    elseif step >= 1 and math_abs(step - math_floor(step + 0.5)) < 1e-6 then
        return string.format("%.0f", val)
    elseif step >= 0.1 then
        return string.format("%.1f", val)
    else
        return string.format("%.2f", val)
    end
end

-- Clips the linear iso-score line (a * x + b * y = s_val) to the finite plot box [x_lo, x_hi] x [y_lo, y_hi].
-- Returns x1, y1, x2, y2 if the line crosses the box, or nil otherwise.
local function clip_iso_line(a, b, s_val, x_lo, x_hi, y_lo, y_hi)
    local pts = {}
    local eps_x = (x_hi - x_lo) * 1e-5
    local eps_y = (y_hi - y_lo) * 1e-5

    local function add_pt(px, py)
        for i = 1, #pts do
            if math_abs(pts[i][1] - px) <= eps_x and math_abs(pts[i][2] - py) <= eps_y then
                return
            end
        end
        pts[#pts + 1] = { px, py }
    end

    if math_abs(b) > 1e-12 then
        local y_left = (s_val - a * x_lo) / b
        if y_left >= y_lo - eps_y and y_left <= y_hi + eps_y then
            add_pt(x_lo, math_min(y_hi, math_max(y_lo, y_left)))
        end
        local y_right = (s_val - a * x_hi) / b
        if y_right >= y_lo - eps_y and y_right <= y_hi + eps_y then
            add_pt(x_hi, math_min(y_hi, math_max(y_lo, y_right)))
        end
    end

    if math_abs(a) > 1e-12 then
        local x_bot = (s_val - b * y_lo) / a
        if x_bot >= x_lo - eps_x and x_bot <= x_hi + eps_x then
            add_pt(math_min(x_hi, math_max(x_lo, x_bot)), y_lo)
        end
        local x_top = (s_val - b * y_hi) / a
        if x_top >= x_lo - eps_x and x_top <= x_hi + eps_x then
            add_pt(math_min(x_hi, math_max(x_lo, x_top)), y_hi)
        end
    end

    if #pts >= 2 then
        return pts[1][1], pts[1][2], pts[2][1], pts[2][2]
    end
    return nil
end

local function dot_sizes_for_point(pt)
    local t = (pt and pt.score_rel) or 0
    local u = 0.12 * t + 0.88 * (t * t * t)
    local core = 4.0 + 13.0 * u
    local border_pad = (core <= 6.5) and 2.0 or 3.0
    return core, core + border_pad, core + 6.0, core + 7.0
end

local function make_preset_button(parent, text, width, height)
    local btn = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    btn:SetSize(width, height)
    if btn.SetBackdrop then
        btn:SetBackdrop({
            bgFile = WHITE_TEX,
            edgeFile = WHITE_TEX,
            edgeSize = 1,
        })
        btn:SetBackdropColor(0.13, 0.15, 0.20, 0.95)
        btn:SetBackdropBorderColor(0.28, 0.32, 0.40, 0.90)
    end
    local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("CENTER", btn, "CENTER", 0, 0)
    lbl:SetText(text)
    btn.label = lbl

    btn:SetScript("OnEnter", function(self)
        if self.SetBackdropColor then
            self:SetBackdropColor(0.20, 0.24, 0.32, 1.0)
            self:SetBackdropBorderColor(0.45, 0.55, 0.72, 1.0)
        end
        if self.tooltip_text then
            GameTooltip:SetOwner(self, "ANCHOR_TOP", 0, 4)
            GameTooltip:SetText(self.tooltip_text, 0.92, 0.94, 0.98, 1, true)
            GameTooltip:Show()
        end
    end)
    btn:SetScript("OnLeave", function(self)
        if self.SetBackdropColor then
            self:SetBackdropColor(0.13, 0.15, 0.20, 0.95)
            self:SetBackdropBorderColor(0.28, 0.32, 0.40, 0.90)
        end
        if self.tooltip_text then
            GameTooltip:Hide()
        end
    end)
    return btn
end

local function show_point_tooltip(btn, pt, dataset)
    local tab = dataset.tab_def
    local c = pt.series.color
    local w = dataset.mana_weight or 0.50
    local mana_pct = math_floor(w * 100 + 0.5)
    local val_pct = 100 - mana_pct

    GameTooltip:SetOwner(btn, "ANCHOR_RIGHT", 8, 0)
    GameTooltip:ClearLines()

    local icon_prefix = pt.icon and ("|T" .. tostring(pt.icon) .. ":16:16:0:0|t ") or ""
    local rank_str = (pt.rank and pt.rank > 0) and (" |cFFAAAAAA(Rank " .. pt.rank .. ")|r") or ""
    GameTooltip:AddLine(icon_prefix .. pt.name .. rank_str, c[1], c[2], c[3])

    local tags = {}
    if pt.is_top then
        tags[#tags + 1] = "|cFFFFD95A#1 Best at this ratio|r"
    elseif pt.rank_order and dataset.visible_points and dataset.visible_points > 0 then
        tags[#tags + 1] = string.format("#%d of %d", pt.rank_order, dataset.visible_points)
    end
    if pt.is_absorb then tags[#tags + 1] = "Absorb" end
    if pt.is_finisher then tags[#tags + 1] = "5 CP" end
    if pt.ot_duration and pt.ot_duration > 0 then
        tags[#tags + 1] = string.format("Over %.1fs", pt.ot_duration)
    end
    if pt.is_cd then tags[#tags + 1] = "Cooldown" end
    if pt.is_aoe then tags[#tags + 1] = "AoE" end
    if #tags > 0 then
        GameTooltip:AddLine(table.concat(tags, "  |  "), 0.72, 0.76, 0.84)
    end

    GameTooltip:AddLine(" ")

    local pct_of_best = (dataset.max_score and dataset.max_score > 0)
        and ((pt.score or 0) / dataset.max_score * 100)
        or 100
    GameTooltip:AddDoubleLine(
        "Weighted Score:",
        string.format("|cFFFFFFFF%.1f%%|r  |cFFFFD95A(%.0f%% of #1)|r", (pt.score or 0) * 100, pct_of_best),
        0.90, 0.92, 0.96, 1, 1, 1
    )
    GameTooltip:AddDoubleLine(
        string.format("  %s (x%d%%):", tab.x_short, val_pct),
        string.format("|cFFFFD24C%s|r  (%.0f%%)", ns.FormatNumber(pt.x), (pt.norm_x or 0) * 100),
        0.74, 0.74, 0.78, 1, 1, 1
    )
    local y_str = pt.is_free and "Free (inf)" or ns.FormatNumber(pt.y)
    GameTooltip:AddDoubleLine(
        string.format("  %s (x%d%%):", tab.y_short, mana_pct),
        string.format("|cFF66E0FF%s|r  (%.0f%%)", y_str, (pt.norm_y or 0) * 100),
        0.74, 0.74, 0.78, 1, 1, 1
    )

    GameTooltip:AddLine(" ")

    if pt.overheal_pct and pt.overheal_pct > 0 then
        GameTooltip:AddDoubleLine(
            string.format("Effective %s (%d%% OH):", tab.effect_word, pt.overheal_pct),
            string.format("|cFFFFB055%s|r  |cFF999999(%s raw)|r", ns.FormatNumber(pt.expected), ns.FormatNumber(pt.raw_expected)),
            0.78, 0.78, 0.78, 1, 1, 1
        )
    else
        GameTooltip:AddDoubleLine(
            "Expected " .. tab.effect_word .. ":",
            ns.FormatNumber(pt.expected),
            0.78, 0.78, 0.78, 1, 1, 1
        )
    end

    if pt.expected_direct_st > 0 and pt.expected_ot_st > 0 then
        GameTooltip:AddDoubleLine(
            "  Direct / Periodic (1 target):",
            string.format("%s / %s", ns.FormatNumber(pt.expected_direct_st), ns.FormatNumber(pt.expected_ot_st)),
            0.62, 0.62, 0.68, 0.85, 0.85, 0.90
        )
    end

    GameTooltip:AddDoubleLine(
        "Cast Time (eff.):",
        string.format("%.2fs", pt.cast_time),
        0.78, 0.78, 0.78, 1, 1, 1
    )

    if pt.is_free then
        GameTooltip:AddDoubleLine(
            tab.cost_label .. " Cost:",
            "0 (Free)",
            0.78, 0.78, 0.78, 0.4, 0.9, 1
        )
    elseif math_abs(pt.cost - pt.cost_actual) >= 1 then
        GameTooltip:AddDoubleLine(
            tab.cost_label .. " Cost:",
            string.format("%.0f (%.0f avg)", pt.cost_actual, pt.cost),
            0.78, 0.78, 0.78, 1, 1, 1
        )
    else
        GameTooltip:AddDoubleLine(
            tab.cost_label .. " Cost:",
            string.format("%.0f", pt.cost),
            0.78, 0.78, 0.78, 1, 1, 1
        )
    end

    if pt.is_aoe then
        local target_desc
        if pt.is_unbounded_aoe then
            target_desc = string.format("%.2fx (%d %s, unbounded)", pt.aoe_mult, pt.aoe_targets_used or 1, (pt.aoe_targets_used == 1) and "target" or "targets")
        elseif pt.aoe_max_targets then
            target_desc = string.format("%.2fx (%d / %d targets)", pt.aoe_mult, pt.aoe_targets_used or pt.aoe_max_targets, pt.aoe_max_targets)
        else
            target_desc = string.format("%.2fx", pt.aoe_mult)
        end

        GameTooltip:AddDoubleLine(
            "AoE Scaling:",
            target_desc,
            0.78, 0.78, 0.78, 0.65, 0.92, 0.65
        )
        GameTooltip:AddDoubleLine(
            "Single-Target " .. tab.effect_word .. ":",
            ns.FormatNumber(pt.expected_st),
            0.65, 0.65, 0.70, 0.85, 0.85, 0.85
        )
    end

    GameTooltip:Show()
end

function Plot.Create(parent, on_hover_change, on_weight_change)
    local widget = CreateFrame("Frame", nil, parent)
    widget.on_hover_change = on_hover_change
    widget.on_weight_change = on_weight_change
    widget.highlighted_base_id = nil
    widget.dataset = nil
    widget.suppress_slider_cb = false

    -- Priority ratio slider bar at top of plot
    local ctrl = CreateFrame("Frame", nil, widget, BackdropTemplateMixin and "BackdropTemplate" or nil)
    ctrl:SetHeight(SLIDER_BAR_HEIGHT)
    ctrl:SetPoint("TOPLEFT", widget, "TOPLEFT", 0, 0)
    ctrl:SetPoint("TOPRIGHT", widget, "TOPRIGHT", 0, 0)
    if ctrl.SetBackdrop then
        ctrl:SetBackdrop({
            bgFile = WHITE_TEX,
            edgeFile = WHITE_TEX,
            edgeSize = 1,
        })
        ctrl:SetBackdropColor(0.10, 0.11, 0.15, 0.96)
        ctrl:SetBackdropBorderColor(0.28, 0.32, 0.40, 0.85)
    end
    widget.ctrl = ctrl

    local left_btn = make_preset_button(ctrl, "HPS 50%", 76, 22)
    left_btn:SetPoint("LEFT", ctrl, "LEFT", 8, 0)
    left_btn.label:SetTextColor(1.0, 0.82, 0.30)
    widget.left_btn = left_btn

    local reset_btn = make_preset_button(ctrl, "50/50", 42, 22)
    reset_btn:SetPoint("RIGHT", ctrl, "RIGHT", -8, 0)
    reset_btn.label:SetTextColor(0.82, 0.86, 0.92)
    reset_btn.tooltip_text = "Reset priority to 50% throughput / 50% mana efficiency."
    widget.reset_btn = reset_btn

    local right_btn = make_preset_button(ctrl, "HPM 50%", 78, 22)
    right_btn:SetPoint("RIGHT", reset_btn, "LEFT", -6, 0)
    right_btn.label:SetTextColor(0.40, 0.88, 1.0)
    widget.right_btn = right_btn

    local slider = CreateFrame("Slider", nil, ctrl, BackdropTemplateMixin and "BackdropTemplate" or nil)
    slider:SetOrientation("HORIZONTAL")
    slider:SetHeight(16)
    slider:SetPoint("LEFT", left_btn, "RIGHT", 10, 0)
    slider:SetPoint("RIGHT", right_btn, "LEFT", -10, 0)
    slider:SetMinMaxValues(0, 100)
    slider:SetValueStep(1)
    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end
    slider:EnableMouse(true)
    widget.slider = slider

    local rail = slider:CreateTexture(nil, "BACKGROUND")
    rail:SetHeight(6)
    rail:SetPoint("LEFT", slider, "LEFT", 4, 0)
    rail:SetPoint("RIGHT", slider, "RIGHT", -4, 0)
    rail:SetColorTexture(0.18, 0.21, 0.28, 1.0)

    local rail_left = slider:CreateTexture(nil, "BORDER")
    rail_left:SetHeight(4)
    rail_left:SetPoint("LEFT", rail, "LEFT", 1, 0)
    rail_left:SetPoint("RIGHT", rail, "CENTER", 0, 0)
    rail_left:SetColorTexture(0.85, 0.68, 0.22, 0.45)

    local rail_right = slider:CreateTexture(nil, "BORDER")
    rail_right:SetHeight(4)
    rail_right:SetPoint("LEFT", rail, "CENTER", 0, 0)
    rail_right:SetPoint("RIGHT", rail, "RIGHT", -1, 0)
    rail_right:SetColorTexture(0.28, 0.72, 0.88, 0.45)

    local mid_tick = slider:CreateTexture(nil, "ARTWORK")
    mid_tick:SetSize(1, 12)
    mid_tick:SetPoint("CENTER", rail, "CENTER", 0, 0)
    mid_tick:SetColorTexture(0.70, 0.75, 0.82, 0.7)

    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(10, 16)
    thumb:SetColorTexture(0.92, 0.95, 1.0, 1.0)
    slider:SetThumbTexture(thumb)

    local function apply_weight(new_weight)
        if not widget.dataset then return end
        local tab_id = widget.dataset.tab_def.id
        ns.SetManaWeight(tab_id, new_weight)
        ns.Data.ComputeScores(widget.dataset, new_weight)
        widget:Render(widget.dataset)
        if widget.on_weight_change then
            widget.on_weight_change(new_weight)
        end
    end

    slider:SetScript("OnValueChanged", function(_, value)
        if widget.suppress_slider_cb then return end
        local rounded = math_floor((value or 50) + 0.5)
        apply_weight(rounded / 100)
    end)

    left_btn:SetScript("OnClick", function() apply_weight(0.0) end)
    right_btn:SetScript("OnClick", function() apply_weight(1.0) end)
    reset_btn:SetScript("OnClick", function() apply_weight(0.5) end)

    -- Plot area inside margins
    local area = CreateFrame("Frame", nil, widget, BackdropTemplateMixin and "BackdropTemplate" or nil)
    area:SetPoint("TOPLEFT", widget, "TOPLEFT", MARGIN_LEFT, -MARGIN_TOP)
    area:SetPoint("BOTTOMRIGHT", widget, "BOTTOMRIGHT", -MARGIN_RIGHT, MARGIN_BOTTOM)
    if area.SetBackdrop then
        area:SetBackdrop({
            bgFile = WHITE_TEX,
            edgeFile = WHITE_TEX,
            edgeSize = 1,
        })
        area:SetBackdropColor(0.06, 0.07, 0.09, 0.96)
        area:SetBackdropBorderColor(0.32, 0.36, 0.44, 0.85)
    end
    widget.area = area

    -- Axis titles
    local y_title = widget:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    y_title:SetPoint("CENTER", area, "LEFT", -58, 0)
    y_title:SetWidth(50)
    y_title:SetJustifyH("CENTER")
    y_title:SetJustifyV("MIDDLE")
    y_title:SetWordWrap(true)
    y_title:SetTextColor(0.82, 0.88, 0.96)
    widget.y_title = y_title

    local x_title = widget:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    x_title:SetPoint("TOP", area, "BOTTOM", 0, -22)
    x_title:SetTextColor(0.82, 0.88, 0.96)
    widget.x_title = x_title

    -- Top "Free (inf)" strip background & label (shown only when free spells are visible)
    local free_bg = area:CreateTexture(nil, "BACKGROUND", nil, 2)
    free_bg:SetColorTexture(0.16, 0.25, 0.34, 0.32)
    free_bg:SetPoint("TOPLEFT", area, "TOPLEFT", 1, -1)
    free_bg:SetPoint("TOPRIGHT", area, "TOPRIGHT", -1, -1)
    free_bg:SetHeight(FREE_STRIP_HEIGHT)
    free_bg:Hide()
    widget.free_bg = free_bg

    local free_label = widget:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    free_label:SetJustifyH("RIGHT")
    free_label:SetTextColor(0.45, 0.88, 1.0)
    free_label:Hide()
    widget.free_label = free_label

    -- Empty state message
    local empty_text = area:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty_text:SetPoint("CENTER", area, "CENTER", 0, 0)
    empty_text:SetJustifyH("CENTER")
    empty_text:Hide()
    widget.empty_text = empty_text

    -- Pools
    widget.grid_lines = {}
    widget.tick_labels = {}
    widget.dash_textures = {}
    widget.iso_lines = {}
    widget.iso_labels = {}
    widget.series_lines = {}
    widget.point_buttons = {}
    widget.active_lines = {}
    widget.active_points = {}

    local function acquire_grid_line(idx)
        local tex = widget.grid_lines[idx]
        if not tex then
            tex = area:CreateTexture(nil, "BACKGROUND", nil, 3)
            widget.grid_lines[idx] = tex
        end
        tex:Show()
        return tex
    end

    local function acquire_tick_label(idx)
        local fs = widget.tick_labels[idx]
        if not fs then
            fs = widget:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            local font_path = fs:GetFont()
            if font_path then
                fs:SetFont(font_path, 10, "")
            end
            fs:SetTextColor(0.68, 0.72, 0.78)
            widget.tick_labels[idx] = fs
        end
        fs:Show()
        return fs
    end

    local function acquire_dash(idx)
        local tex = widget.dash_textures[idx]
        if not tex then
            tex = area:CreateTexture(nil, "BORDER")
            tex:SetColorTexture(0.50, 0.78, 0.96, 0.65)
            widget.dash_textures[idx] = tex
        end
        tex:Show()
        return tex
    end

    local function acquire_iso_line(idx)
        local line = widget.iso_lines[idx]
        if not line then
            line = area:CreateLine(nil, "BORDER")
            widget.iso_lines[idx] = line
        end
        line:Show()
        return line
    end

    local function acquire_iso_label(idx)
        local fs = widget.iso_labels[idx]
        if not fs then
            fs = area:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            local font_path = fs:GetFont()
            if font_path then
                fs:SetFont(font_path, 9, "")
            end
            fs:SetShadowOffset(1, -1)
            fs:SetShadowColor(0, 0, 0, 0.95)
            widget.iso_labels[idx] = fs
        end
        fs:Show()
        return fs
    end

    local function acquire_series_line(idx)
        local line = widget.series_lines[idx]
        if not line then
            line = area:CreateLine(nil, "ARTWORK")
            widget.series_lines[idx] = line
        end
        line:Show()
        return line
    end

    local function create_circle_texture(btn, layer, sublevel, size)
        local tex = btn:CreateTexture(nil, layer, nil, sublevel)
        tex:SetSize(size, size)
        tex:SetPoint("CENTER", btn, "CENTER", 0, 0)
        tex:SetTexture(WHITE_TEX)
        local mask = btn:CreateMaskTexture()
        mask:SetTexture(MASK_CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(tex)
        tex:AddMaskTexture(mask)
        return tex
    end

    local function acquire_point_button(idx)
        local btn = widget.point_buttons[idx]
        if not btn then
            btn = CreateFrame("Button", nil, area)
            btn:SetSize(18, 18)

            btn.ring = create_circle_texture(btn, "ARTWORK", 1, 18)
            btn.ring:SetVertexColor(1, 1, 1, 0.95)
            btn.ring:Hide()

            btn.top_ring = create_circle_texture(btn, "ARTWORK", 1, 18)
            btn.top_ring:SetVertexColor(1.0, 0.88, 0.35, 0.95)
            btn.top_ring:Hide()

            btn.border = create_circle_texture(btn, "ARTWORK", 2, 12)
            btn.border:SetVertexColor(0.04, 0.05, 0.07, 0.96)

            btn.dot = create_circle_texture(btn, "ARTWORK", 3, 9)

            local rlbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            local font_path = rlbl:GetFont()
            if font_path then
                rlbl:SetFont(font_path, 10, "")
            end
            rlbl:SetShadowOffset(1, -1)
            rlbl:SetShadowColor(0, 0, 0, 1)
            rlbl:SetPoint("BOTTOMLEFT", btn, "CENTER", 6, 2)
            btn.rank_label = rlbl

            btn:SetScript("OnEnter", function(self)
                if not self.pt or not widget.dataset then return end
                self.hovered = true
                local core, border, _, hover_ring = dot_sizes_for_point(self.pt)
                self.ring:SetSize(hover_ring + 2, hover_ring + 2)
                self.ring:Show()
                self.dot:SetSize(core + 2, core + 2)
                self.border:SetSize(border + 2, border + 2)
                widget:SetHighlightBaseID(self.pt.base_id)
                if widget.on_hover_change then
                    widget.on_hover_change(self.pt.base_id)
                end
                show_point_tooltip(self, self.pt, widget.dataset)
            end)

            btn:SetScript("OnLeave", function(self)
                self.hovered = false
                self.ring:Hide()
                GameTooltip:Hide()
                widget:SetHighlightBaseID(nil)
                widget:ApplyHighlight()
                if widget.on_hover_change then
                    widget.on_hover_change(nil)
                end
            end)

            widget.point_buttons[idx] = btn
        end
        btn.hovered = false
        btn.ring:Hide()
        btn.top_ring:Hide()
        btn:Show()
        return btn
    end

    function widget:ApplyHighlight()
        local hi = self.highlighted_base_id
        local base_lvl = area:GetFrameLevel()

        for _, item in ipairs(self.active_lines) do
            local c = item.color
            if not hi then
                item.line:SetThickness(1.8)
                item.line:SetColorTexture(c[1], c[2], c[3], item.is_free_link and 0.45 or 0.62)
            elseif item.base_id == hi then
                item.line:SetThickness(3.2)
                item.line:SetColorTexture(c[1], c[2], c[3], 1.0)
            else
                item.line:SetThickness(1.4)
                item.line:SetColorTexture(c[1], c[2], c[3], 0.14)
            end
        end

        for _, btn in ipairs(self.active_points) do
            local pt = btn.pt
            local core, border, top_halo = dot_sizes_for_point(pt)
            local is_top = pt and pt.is_top
            local t = (pt and pt.score_rel) or 0

            if is_top then
                btn.top_ring:SetSize(top_halo, top_halo)
                btn.top_ring:Show()
            else
                btn.top_ring:Hide()
            end

            if not btn.hovered then
                btn.dot:SetSize(core, core)
                btn.border:SetSize(border, border)
            end

            if not hi then
                local base_alpha = is_top and 1.0 or (0.28 + 0.72 * (t ^ 1.5))
                btn:SetAlpha(base_alpha)
                btn:SetFrameLevel(base_lvl + (is_top and 15 or (5 + math_floor(t * 8))))
            elseif pt.base_id == hi then
                btn:SetAlpha(1.0)
                btn:SetFrameLevel(base_lvl + (btn.hovered and 24 or 18))
            else
                btn:SetAlpha(0.14)
                btn:SetFrameLevel(base_lvl + 4)
            end
        end
    end

    function widget:SetHighlightBaseID(base_id)
        if self.highlighted_base_id == base_id then
            return
        end
        self.highlighted_base_id = base_id
        self:ApplyHighlight()
    end

    function widget:Render(dataset)
        self.dataset = dataset

        for i = 1, #self.grid_lines do self.grid_lines[i]:Hide() end
        for i = 1, #self.tick_labels do self.tick_labels[i]:Hide() end
        for i = 1, #self.dash_textures do self.dash_textures[i]:Hide() end
        for i = 1, #self.iso_lines do self.iso_lines[i]:Hide() end
        for i = 1, #self.iso_labels do self.iso_labels[i]:Hide() end
        for i = 1, #self.series_lines do self.series_lines[i]:Hide() end
        for i = 1, #self.point_buttons do self.point_buttons[i]:Hide() end
        wipe(self.active_lines)
        wipe(self.active_points)
        self.free_bg:Hide()
        self.free_label:Hide()
        self.empty_text:Hide()

        if not dataset then
            return
        end

        local tab = dataset.tab_def
        local w_mana = dataset.mana_weight or ns.GetManaWeight(tab.id)
        local mana_pct = math_floor(w_mana * 100 + 0.5)
        local val_pct = 100 - mana_pct

        self.suppress_slider_cb = true
        self.slider:SetValue(mana_pct)
        self.suppress_slider_cb = false

        self.left_btn.label:SetText(string.format("%s %d%%", tab.x_short, val_pct))
        self.left_btn.tooltip_text = string.format("Click to prioritize 100%% %s (0%% %s).", tab.x_short, tab.y_short)
        self.right_btn.label:SetText(string.format("%s %d%%", tab.y_short, mana_pct))
        self.right_btn.tooltip_text = string.format("Click to prioritize 100%% %s (0%% %s).", tab.y_short, tab.x_short)
        self.reset_btn.tooltip_text = string.format("Reset priority to 50%% %s / 50%% %s.", tab.x_short, tab.y_short)

        self.x_title:SetText(tab.x_label)
        self.y_title:SetText(tab.y_label:gsub(" ", "\n"))

        local w = area:GetWidth()
        local h = area:GetHeight()
        if not w or not h or w < 40 or h < 40 then
            return
        end

        if dataset.visible_points == 0 then
            if dataset.total_points == 0 then
                self.empty_text:SetText("No known " .. tab.resource_name:lower() .. " " .. tab.effect_word:lower() .. " spells to plot.")
            else
                self.empty_text:SetText("All spells are hidden.\nClick spells in the legend on the right to display them.")
            end
            self.empty_text:Show()
            return
        end

        -- Collect bounds across visible points
        local min_x, max_x = math_huge, -math_huge
        local min_y, max_y = math_huge, -math_huge
        local has_finite_y = false
        local has_free = false

        for _, s in ipairs(dataset.series) do
            if not s.hidden then
                for _, pt in ipairs(s.points) do
                    if pt.x < min_x then min_x = pt.x end
                    if pt.x > max_x then max_x = pt.x end
                    if pt.is_free then
                        has_free = true
                    else
                        has_finite_y = true
                        if pt.y < min_y then min_y = pt.y end
                        if pt.y > max_y then max_y = pt.y end
                    end
                end
            end
        end

        local main_h = has_free and math_max(40, h - FREE_STRIP_HEIGHT) or h

        local x_lo, x_hi, x_ticks, x_step = compute_axis_scale(min_x, max_x, math_floor(w / 90))
        local y_lo, y_hi, y_ticks, y_step
        if has_finite_y then
            y_lo, y_hi, y_ticks, y_step = compute_axis_scale(min_y, max_y, math_floor(main_h / 55))
        else
            y_lo, y_hi, y_ticks, y_step = 0, 10, {}, 2
        end

        local function map_x(val)
            return ((val - x_lo) / (x_hi - x_lo)) * w
        end

        local function map_y(val, is_free)
            if is_free then
                return main_h + FREE_STRIP_HEIGHT * 0.5
            end
            return ((val - y_lo) / (y_hi - y_lo)) * main_h
        end

        local grid_idx = 0
        local tick_idx = 0

        -- Vertical gridlines & X-axis tick labels
        for _, tv in ipairs(x_ticks) do
            local px = map_x(tv)
            if px >= 1 and px <= w - 1 then
                grid_idx = grid_idx + 1
                local gl = acquire_grid_line(grid_idx)
                gl:ClearAllPoints()
                gl:SetColorTexture(1, 1, 1, 0.06)
                gl:SetSize(1, h - 2)
                gl:SetPoint("BOTTOMLEFT", area, "BOTTOMLEFT", px, 1)

                tick_idx = tick_idx + 1
                local lbl = acquire_tick_label(tick_idx)
                lbl:ClearAllPoints()
                lbl:SetJustifyH("CENTER")
                lbl:SetText(format_tick(tv, x_step))
                lbl:SetPoint("TOP", area, "BOTTOMLEFT", px, -5)
            end
        end

        -- Horizontal gridlines & Y-axis tick labels
        if has_finite_y then
            for _, tv in ipairs(y_ticks) do
                local py = map_y(tv, false)
                if py >= 1 and py <= main_h - 4 then
                    grid_idx = grid_idx + 1
                    local gl = acquire_grid_line(grid_idx)
                    gl:ClearAllPoints()
                    gl:SetColorTexture(1, 1, 1, 0.06)
                    gl:SetSize(w - 2, 1)
                    gl:SetPoint("BOTTOMLEFT", area, "BOTTOMLEFT", 1, py)

                    tick_idx = tick_idx + 1
                    local lbl = acquire_tick_label(tick_idx)
                    lbl:ClearAllPoints()
                    lbl:SetJustifyH("RIGHT")
                    lbl:SetText(format_tick(tv, y_step))
                    lbl:SetPoint("RIGHT", area, "BOTTOMLEFT", -7, py)
                end
            end
        end

        -- Labeled Rotating Iso-Score Contour Lines (% of #1 finite spell score)
        if has_finite_y and area.CreateLine and dataset.max_x and dataset.max_x > 0 and dataset.max_y and dataset.max_y > 0 then
            local a = (1.0 - w_mana) / dataset.max_x
            local b = w_mana / dataset.max_y
            local s_top = dataset.max_finite_score or 0

            if s_top > 0 then
                local CONTOUR_LEVELS = {
                    { pct = 1.00, label = "100%", thick = 1.8, r = 1.00, g = 0.86, b = 0.35, a = 0.68, tr = 1.00, tg = 0.88, tb = 0.38, ta = 0.95 },
                    { pct = 0.95, label = "95%",  thick = 1.3, r = 1.00, g = 0.84, b = 0.44, a = 0.38, tr = 1.00, tg = 0.84, tb = 0.48, ta = 0.78 },
                    { pct = 0.90, label = "90%",  thick = 1.2, r = 0.95, g = 0.86, b = 0.58, a = 0.28, tr = 0.94, tg = 0.86, tb = 0.62, ta = 0.70 },
                    { pct = 0.80, label = "80%",  thick = 1.0, r = 0.72, g = 0.84, b = 0.98, a = 0.18, tr = 0.70, tg = 0.80, tb = 0.94, ta = 0.58 },
                    { pct = 0.70, label = "70%",  thick = 1.0, r = 0.72, g = 0.84, b = 0.98, a = 0.15, tr = 0.66, tg = 0.76, tb = 0.90, ta = 0.52 },
                    { pct = 0.60, label = "60%",  thick = 1.0, r = 0.72, g = 0.84, b = 0.98, a = 0.13, tr = 0.62, tg = 0.72, tb = 0.86, ta = 0.46 },
                    { pct = 0.50, label = "50%",  thick = 1.0, r = 0.72, g = 0.84, b = 0.98, a = 0.11, tr = 0.58, tg = 0.68, tb = 0.82, ta = 0.42 },
                    { pct = 0.40, label = "40%",  thick = 1.0, r = 0.72, g = 0.84, b = 0.98, a = 0.10, tr = 0.55, tg = 0.64, tb = 0.78, ta = 0.38 },
                }

                local iso_idx = 0
                local lbl_idx = 0
                local placed_labels = {}

                local function label_collides(lx, ly)
                    for i = 1, #placed_labels do
                        if math_abs(placed_labels[i][1] - lx) < 26 and math_abs(placed_labels[i][2] - ly) < 13 then
                            return true
                        end
                    end
                    return false
                end

                for _, lv in ipairs(CONTOUR_LEVELS) do
                    local x1, y1, x2, y2 = clip_iso_line(a, b, s_top * lv.pct, x_lo, x_hi, y_lo, y_hi)
                    if x1 then
                        local px1, py1 = map_x(x1), map_y(y1, false)
                        local px2, py2 = map_x(x2), map_y(y2, false)

                        iso_idx = iso_idx + 1
                        local line = acquire_iso_line(iso_idx)
                        line:SetStartPoint("BOTTOMLEFT", area, px1, py1)
                        line:SetEndPoint("BOTTOMLEFT", area, px2, py2)
                        line:SetThickness(lv.thick)
                        line:SetColorTexture(lv.r, lv.g, lv.b, lv.a)

                        -- Pick the upper-rightmost endpoint for the % threshold label, nudged cleanly inside the plot
                        local ex, ey
                        if (py1 + px1 * 0.25) >= (py2 + px2 * 0.25) then
                            ex, ey = px1, py1
                        else
                            ex, ey = px2, py2
                        end

                        local lx = math_min(w - 18, math_max(18, ex))
                        local ly = math_min(main_h - 9, math_max(10, ey))
                        if math_abs(ex - w) < 4 then
                            lx = w - 17
                        end
                        if math_abs(ey - main_h) < 4 then
                            ly = main_h - 9
                        end

                        if not label_collides(lx, ly) then
                            lbl_idx = lbl_idx + 1
                            local fs = acquire_iso_label(lbl_idx)
                            fs:ClearAllPoints()
                            fs:SetPoint("CENTER", area, "BOTTOMLEFT", lx, ly)
                            fs:SetText(lv.label)
                            fs:SetTextColor(lv.tr, lv.tg, lv.tb, lv.ta)
                            placed_labels[#placed_labels + 1] = { lx, ly }
                        end
                    end
                end
            end
        end

        -- Top "Free (inf)" strip + dashed separator
        if has_free then
            self.free_bg:Show()
            self.free_label:ClearAllPoints()
            self.free_label:SetText(tab.free_label)
            self.free_label:SetPoint("RIGHT", area, "BOTTOMLEFT", -7, main_h + FREE_STRIP_HEIGHT * 0.5)
            self.free_label:Show()

            local dash_idx = 0
            local dash_w = 6
            local gap_w = 5
            local x_pos = 2
            while x_pos < w - 2 do
                dash_idx = dash_idx + 1
                local d = acquire_dash(dash_idx)
                d:ClearAllPoints()
                d:SetSize(math_min(dash_w, w - 2 - x_pos), 1)
                d:SetPoint("BOTTOMLEFT", area, "BOTTOMLEFT", x_pos, main_h)
                x_pos = x_pos + dash_w + gap_w
            end
        end

        -- Plot lines & dots per spell family
        local line_idx = 0
        local pt_idx = 0

        for _, s in ipairs(dataset.series) do
            if not s.hidden and #s.points > 0 then
                local c = s.color
                local prev_px, prev_py, prev_free

                for _, pt in ipairs(s.points) do
                    local px = map_x(pt.x)
                    local py = map_y(pt.y, pt.is_free)

                    if prev_px ~= nil and area.CreateLine then
                        line_idx = line_idx + 1
                        local line = acquire_series_line(line_idx)
                        local is_free_link = (pt.is_free ~= prev_free)
                        line:SetStartPoint("BOTTOMLEFT", area, prev_px, prev_py)
                        line:SetEndPoint("BOTTOMLEFT", area, px, py)
                        line:SetThickness(1.8)
                        line:SetColorTexture(c[1], c[2], c[3], is_free_link and 0.45 or 0.62)

                        self.active_lines[#self.active_lines + 1] = {
                            line = line,
                            base_id = s.base_id,
                            color = c,
                            is_free_link = is_free_link,
                        }
                    end

                    pt_idx = pt_idx + 1
                    local btn = acquire_point_button(pt_idx)
                    btn.pt = pt
                    local core = dot_sizes_for_point(pt)
                    local hit_size = math_max(16, core + 4)
                    btn:SetSize(hit_size, hit_size)
                    btn:ClearAllPoints()
                    btn:SetPoint("CENTER", area, "BOTTOMLEFT", px, py)
                    btn.dot:SetVertexColor(c[1], c[2], c[3], 1.0)

                    if pt.rank and pt.rank > 0 then
                        btn.rank_label:ClearAllPoints()
                        btn.rank_label:SetPoint("BOTTOMLEFT", btn, "CENTER", core * 0.45 + 3, core * 0.25 + 1)
                        btn.rank_label:SetText(tostring(pt.rank))
                        btn.rank_label:SetTextColor(
                            math_min(1, c[1] + 0.14),
                            math_min(1, c[2] + 0.14),
                            math_min(1, c[3] + 0.14)
                        )
                        btn.rank_label:Show()
                    else
                        btn.rank_label:Hide()
                    end

                    self.active_points[#self.active_points + 1] = btn

                    prev_px, prev_py, prev_free = px, py, pt.is_free
                end
            end
        end

        self:ApplyHighlight()
    end

    area:SetScript("OnSizeChanged", function()
        if widget.dataset and widget:IsVisible() then
            widget:Render(widget.dataset)
        end
    end)

    return widget
end
