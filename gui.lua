-- VW gui module v2: auto-builds panel from registered modules' schema.
-- Widget types: toggle, slider, cycle, button, section.

local VW = _G.VW
if not VW then error("VW: load core.lua first") end

local Players          = game:GetService("Players")
local UIS              = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local CoreGui          = game:GetService("CoreGui")
local LP               = Players.LocalPlayer

local M = {
    config = { gui_visible = true, gui_scale = 1.0 },
    schema = { section = nil, widgets = {} },
}

-- ============================================================
-- THEME / CONSTANTS
-- ============================================================
local WIDTH, HEIGHT, HEADER_H = 340, 460, 30

local THEME = {
    bg      = Color3.fromRGB(18, 18, 22),
    bg2     = Color3.fromRGB(27, 27, 34),
    bg3     = Color3.fromRGB(38, 38, 47),
    stroke  = Color3.fromRGB(55, 55, 66),
    text    = Color3.fromRGB(230, 230, 235),
    dim     = Color3.fromRGB(140, 140, 155),
    accent  = Color3.fromRGB(88, 140, 235),
    on      = Color3.fromRGB(80, 180, 110),
    off     = Color3.fromRGB(64, 64, 76),
    font    = Enum.Font.GothamMedium,
    fontB   = Enum.Font.GothamBold,
    mono    = Enum.Font.Code,
    tween   = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

-- ============================================================
-- HELPERS
-- ============================================================
local function new(class, props, children)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do o[k] = v end
    for _, c in ipairs(children or {}) do c.Parent = o end
    return o
end

local function corner(r)
    return new("UICorner", { CornerRadius = r or UDim.new(0, 6) })
end

local function label(parent, text, size, pos, align)
    return new("TextLabel", {
        Size = size,
        Position = pos or UDim2.new(),
        BackgroundTransparency = 1,
        Text = text,
        TextColor3 = THEME.text,
        Font = THEME.font,
        TextSize = 12,
        TextXAlignment = align or Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = parent,
    })
end

local function isPress(i)
    return i.UserInputType == Enum.UserInputType.MouseButton1
        or i.UserInputType == Enum.UserInputType.Touch
end

local function isMove(i)
    return i.UserInputType == Enum.UserInputType.MouseMovement
        or i.UserInputType == Enum.UserInputType.Touch
end

-- Runs fn now (instant) and again whenever this module/key changes.
local function bind(mod, key, fn)
    fn(true)
    VW.track(VW.on("config_changed", function(m, k)
        if m == mod and k == key then fn(false) end
    end))
end

local order = 0
local function nextOrd()
    order = order + 1
    return order
end

-- ============================================================
-- ROOT
-- ============================================================
local gui = new("ScreenGui", {
    Name = "VW_GUI",
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 999,
})
if not pcall(function() gui.Parent = CoreGui end) then
    gui.Parent = LP:WaitForChild("PlayerGui")
end

local panel = new("Frame", {
    Name = "Panel",
    Size = UDim2.fromOffset(WIDTH, HEIGHT),
    Position = UDim2.fromOffset(20, 20),
    BackgroundColor3 = THEME.bg,
    BorderSizePixel = 0,
    ClipsDescendants = true,
    Parent = gui,
}, {
    corner(),
    new("UIStroke", { Color = THEME.stroke, Thickness = 1 }),
})
local uiScale = new("UIScale", { Parent = panel })

-- Header (also the drag handle)
local header = new("Frame", {
    Name = "Header",
    Size = UDim2.new(1, 0, 0, HEADER_H),
    BackgroundColor3 = THEME.bg2,
    BorderSizePixel = 0,
    Parent = panel,
}, { corner() })

label(header, "VW Overlay  v" .. VW.version, UDim2.new(1, -40, 1, 0), UDim2.fromOffset(10, 0)).Font = THEME.fontB

local minBtn = new("TextButton", {
    Size = UDim2.fromOffset(24, 24),
    Position = UDim2.new(1, -28, 0, 3),
    BackgroundTransparency = 1,
    Text = "-",
    TextColor3 = THEME.dim,
    Font = THEME.fontB,
    TextSize = 18,
    AutoButtonColor = false,
    Parent = header,
})

-- Body
local body = new("Frame", {
    Size = UDim2.new(1, 0, 1, -HEADER_H),
    Position = UDim2.fromOffset(0, HEADER_H),
    BackgroundTransparency = 1,
    Parent = panel,
})

local tabBar = new("Frame", {
    Size = UDim2.new(1, -12, 0, 26),
    Position = UDim2.fromOffset(6, 6),
    BackgroundColor3 = THEME.bg2,
    BorderSizePixel = 0,
    Parent = body,
}, {
    corner(UDim.new(0, 4)),
    new("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        Padding = UDim.new(0, 3),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }),
    new("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 3) }),
})

local content = new("Frame", {
    Size = UDim2.new(1, -12, 1, -40),
    Position = UDim2.fromOffset(6, 38),
    BackgroundTransparency = 1,
    Parent = body,
})

-- Drag
do
    local dragging, startInput, startPos = false, nil, nil
    VW.track(header.InputBegan:Connect(function(i)
        if isPress(i) and not (i.Position and minBtn.AbsolutePosition and false) then
            dragging, startInput, startPos = true, i.Position, panel.Position
        end
    end))
    VW.track(UIS.InputChanged:Connect(function(i)
        if dragging and isMove(i) then
            local d = i.Position - startInput
            panel.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + d.X,
                startPos.Y.Scale, startPos.Y.Offset + d.Y
            )
        end
    end))
    VW.track(UIS.InputEnded:Connect(function(i)
        if isPress(i) then dragging = false end
    end))
end

-- Minimize
do
    local collapsed = false
    VW.track(minBtn.MouseButton1Click:Connect(function()
        collapsed = not collapsed
        body.Visible = not collapsed
        panel.Size = UDim2.fromOffset(WIDTH, collapsed and HEADER_H or HEIGHT)
        minBtn.Text = collapsed and "+" or "-"
    end))
end

-- ============================================================
-- PAGES & TABS
-- ============================================================
local pages      = {}   -- [section] = ScrollingFrame
local tabs       = {}   -- [section] = TextButton
local tabOrder   = {}   -- ordered section names
local activeSection = nil

local function getPage(section)
    if pages[section] then return pages[section] end
    local sf = new("ScrollingFrame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = THEME.stroke,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Visible = false,
        Parent = content,
    }, {
        new("UIListLayout", {
            Padding = UDim.new(0, 5),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }),
        new("UIPadding", { PaddingRight = UDim.new(0, 6) }),
    })
    pages[section] = sf
    return sf
end

local function relayoutTabs()
    local n = #tabOrder
    if n == 0 then return end
    for _, name in ipairs(tabOrder) do
        tabs[name].Size = UDim2.new(1 / n, -4, 1, -6)
    end
end

local function selectSection(section)
    activeSection = section
    for name, p in pairs(pages) do p.Visible = (name == section) end
    for name, t in pairs(tabs) do
        local active = name == section
        TweenService:Create(t, THEME.tween, {
            BackgroundColor3 = active and THEME.accent or THEME.bg3,
            TextColor3 = active and Color3.new(1, 1, 1) or THEME.dim,
        }):Play()
    end
end

local function ensureTab(section)
    if tabs[section] then return end
    local b = new("TextButton", {
        BackgroundColor3 = THEME.bg3,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = section,
        Font = THEME.font,
        TextSize = 12,
        TextColor3 = THEME.dim,
        Parent = tabBar,
    }, { corner(UDim.new(0, 4)) })
    tabs[section] = b
    table.insert(tabOrder, section)
    VW.track(b.MouseButton1Click:Connect(function() selectSection(section) end))
    relayoutTabs()
    if not activeSection then selectSection(section) end
end

-- ============================================================
-- WIDGETS
-- ============================================================
local function row(parent, height)
    return new("Frame", {
        Size = UDim2.new(1, 0, 0, height),
        BackgroundColor3 = THEME.bg2,
        BorderSizePixel = 0,
        LayoutOrder = nextOrd(),
        Parent = parent,
    }, { corner(UDim.new(0, 4)) })
end

local function toggle(parent, mod, w)
    local r = row(parent, 28)
    label(r, w.label, UDim2.new(1, -54, 1, 0), UDim2.fromOffset(10, 0))

    local sw = new("TextButton", {
        Size = UDim2.fromOffset(34, 18),
        Position = UDim2.new(1, -44, 0.5, -9),
        BackgroundColor3 = THEME.off,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        Parent = r,
    }, { corner(UDim.new(1, 0)) })

    local knob = new("Frame", {
        Size = UDim2.fromOffset(14, 14),
        Position = UDim2.fromOffset(2, 2),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = sw,
    }, { corner(UDim.new(1, 0)) })

    local function refresh(instant)
        local on = VW.get(mod, w.key) and true or false
        local info = instant and TweenInfo.new(0) or THEME.tween
        TweenService:Create(sw, info, { BackgroundColor3 = on and THEME.on or THEME.off }):Play()
        TweenService:Create(knob, info, {
            Position = on and UDim2.fromOffset(18, 2) or UDim2.fromOffset(2, 2),
        }):Play()
    end

    VW.track(sw.MouseButton1Click:Connect(function() VW.toggle(mod, w.key) end))
    bind(mod, w.key, refresh)
end

local function slider(parent, mod, w)
    local min, max, step = w.min or 0, w.max or 100, w.step or 1
    local r = row(parent, 42)

    label(r, w.label, UDim2.new(1, -70, 0, 18), UDim2.fromOffset(10, 4))
    local valLbl = label(r, "", UDim2.new(0, 60, 0, 18), UDim2.new(1, -70, 0, 4), Enum.TextXAlignment.Right)
    valLbl.TextColor3 = THEME.accent
    valLbl.Font = THEME.mono

    local track = new("Frame", {
        Size = UDim2.new(1, -20, 0, 6),
        Position = UDim2.new(0, 10, 0, 28),
        BackgroundColor3 = THEME.bg3,
        BorderSizePixel = 0,
        Parent = r,
    }, { corner(UDim.new(1, 0)) })

    local fill = new("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = THEME.accent,
        BorderSizePixel = 0,
        Parent = track,
    }, { corner(UDim.new(1, 0)) })

    -- Whole bottom strip is the hit area, not just the 6px track
    local hit = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 22),
        Position = UDim2.new(0, 0, 0, 20),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        Parent = r,
    })

    local function fmtv(v)
        if w.fmt then
            local ok, s = pcall(string.format, w.fmt, v)
            if ok then return s end
        end
        return tostring(v)
    end

    local function refresh(instant)
        local v = math.clamp(tonumber(VW.get(mod, w.key)) or min, min, max)
        local a = (max > min) and (v - min) / (max - min) or 0
        local info = instant and TweenInfo.new(0) or THEME.tween
        TweenService:Create(fill, info, { Size = UDim2.new(a, 0, 1, 0) }):Play()
        valLbl.Text = fmtv(v)
    end

    local dragging = false
    local function apply(x)
        local a = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local v = min + (max - min) * a
        v = math.floor(v / step + 0.5) * step
        v = tonumber(string.format("%.6f", math.clamp(v, min, max)))
        if VW.get(mod, w.key) ~= v then VW.set(mod, w.key, v) end
    end

    VW.track(hit.InputBegan:Connect(function(i)
        if isPress(i) then dragging = true; apply(i.Position.X) end
    end))
    VW.track(UIS.InputChanged:Connect(function(i)
        if dragging and isMove(i) then apply(i.Position.X) end
    end))
    VW.track(UIS.InputEnded:Connect(function(i)
        if isPress(i) then dragging = false end
    end))

    bind(mod, w.key, refresh)
end

local function cycle(parent, mod, w)
    local opts = w.options or {}
    local r = row(parent, 28)
    label(r, w.label, UDim2.new(1, -120, 1, 0), UDim2.fromOffset(10, 0))

    local btn = new("TextButton", {
        Size = UDim2.fromOffset(100, 18),
        Position = UDim2.new(1, -108, 0.5, -9),
        BackgroundColor3 = THEME.bg3,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        TextColor3 = THEME.text,
        Font = THEME.mono,
        TextSize = 12,
        Parent = r,
    }, { corner(UDim.new(0, 4)) })

    local function step(dir)
        if #opts == 0 then return end
        local cur = VW.get(mod, w.key)
        local idx = 1
        for i, v in ipairs(opts) do
            if v == cur then idx = i; break end
        end
        idx = ((idx - 1 + dir) % #opts) + 1
        VW.set(mod, w.key, opts[idx])
    end

    VW.track(btn.MouseButton1Click:Connect(function() step(1) end))   -- LMB: next
    VW.track(btn.MouseButton2Click:Connect(function() step(-1) end))  -- RMB: previous

    bind(mod, w.key, function() btn.Text = tostring(VW.get(mod, w.key)) end)
end

local function button(parent, mod, w)
    local b = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 28),
        BackgroundColor3 = THEME.bg3,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = w.label or tostring(w.key),
        TextColor3 = THEME.text,
        Font = THEME.font,
        TextSize = 12,
        LayoutOrder = nextOrd(),
        Parent = parent,
    }, { corner(UDim.new(0, 4)) })

    VW.track(b.MouseButton1Click:Connect(function()
        -- Prefer an explicit callback in the schema, else a module method named by key
        local fn = w.onClick
        if not fn then
            local m = VW.modules[mod]
            fn = m and m[w.key]
        end
        if type(fn) == "function" then
            local ok, err = pcall(fn)
            if not ok then warn("[VW] button '" .. tostring(w.key) .. "': " .. tostring(err)) end
        end
    end))
end

local function sectionHeader(parent, _, w)
    local r = new("Frame", {
        Size = UDim2.new(1, 0, 0, 20),
        BackgroundTransparency = 1,
        LayoutOrder = nextOrd(),
        Parent = parent,
    })
    local l = label(r, string.upper(w.label or ""), UDim2.new(1, 0, 1, 0), UDim2.fromOffset(4, 0))
    l.TextColor3 = THEME.dim
    l.Font = THEME.fontB
    l.TextSize = 11
end

local BUILDERS = {
    toggle  = toggle,
    slider  = slider,
    cycle   = cycle,
    button  = button,
    section = sectionHeader,
}

local function buildFromSchema(name, schema)
    if not schema then return end
    local section = schema.section or name
    local page = getPage(section)
    ensureTab(section)
    for _, w in ipairs(schema.widgets or {}) do
        local f = BUILDERS[w.type]
        if f then f(page, name, w)
        else warn("[VW] unknown widget type '" .. tostring(w.type) .. "' in module " .. tostring(name)) end
    end
end

-- ============================================================
-- GUI SETTINGS BINDINGS
-- ============================================================
bind("gui", "gui_scale", function()
    uiScale.Scale = tonumber(VW.get("gui", "gui_scale")) or 1
end)

-- ============================================================
-- BUILD
-- ============================================================
VW.track(VW.on("module_registered", function(name, mod)
    if mod.schema then buildFromSchema(name, mod.schema) end
end))

for _, name in ipairs(VW.module_order) do
    local mod = VW.modules[name]
    if mod and mod.schema then buildFromSchema(name, mod.schema) end
end

-- ============================================================
-- KEYBIND
-- ============================================================
VW.track(UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.Insert then
        gui.Enabled = not gui.Enabled
    end
end))

-- ============================================================
-- UNLOAD
-- ============================================================
M.unload = function()
    gui:Destroy()
end

VW.register_module("gui", M)
return M
