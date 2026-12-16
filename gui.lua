-- VW gui module: panel with tabs, widgets, keybind editor, status line.
-- Auto-builds from registered modules' schema.

local VW = _G.VW
if not VW then error("VW: load core.lua first") end

local Players          = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService       = game:GetService("RunService")
local CoreGui          = game:GetService("CoreGui")
local LP               = Players.LocalPlayer

local M = {}
M.config = {}
M.schema = {section = nil, widgets = {}}

-- ============================================================
-- ROOT
-- ============================================================
local gui = Instance.new("ScreenGui")
gui.Name = "VW_GUI"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 999
local ok = pcall(function() gui.Parent = CoreGui end)
if not ok then gui.Parent = LP:WaitForChild("PlayerGui") end

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.Size = UDim2.new(0, 360, 0, 520)
panel.Position = UDim2.new(0, 20, 0, 20)
panel.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
panel.BackgroundTransparency = 0.05
panel.BorderSizePixel = 0
panel.Active = true
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 6)
local stroke = Instance.new("UIStroke", panel)
stroke.Color = Color3.fromRGB(60, 60, 70)
stroke.Thickness = 1

local titlebar = Instance.new("Frame")
titlebar.Size = UDim2.new(1, 0, 0, 28)
titlebar.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
titlebar.BorderSizePixel = 0
titlebar.Active = true
titlebar.Parent = panel
Instance.new("UICorner", titlebar).CornerRadius = UDim.new(0, 6)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -60, 1, 0)
title.Position = UDim2.new(0, 10, 0, 0)
title.BackgroundTransparency = 1
title.Text = "VW Overlay v" .. VW.version
title.TextColor3 = Color3.fromRGB(230, 230, 230)
title.Font = Enum.Font.Code
title.TextSize = 12
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = titlebar

local drag = Instance.new("TextButton")
drag.Size = UDim2.new(1, 0, 1, 0)
drag.BackgroundTransparency = 1
drag.Text = ""
drag.Parent = titlebar

local close = Instance.new("TextButton")
close.Size = UDim2.new(0, 24, 0, 20)
close.Position = UDim2.new(1, -28, 0, 4)
close.BackgroundColor3 = Color3.fromRGB(80, 30, 30)
close.BorderSizePixel = 0
close.Text = "X"
close.TextColor3 = Color3.fromRGB(255, 255, 255)
close.Font = Enum.Font.Code
close.TextSize = 12
close.Parent = titlebar
Instance.new("UICorner", close).CornerRadius = UDim.new(0, 3)
close.MouseButton1Click:Connect(function() panel.Visible = false end)

-- drag
local drag_start, drag_pos
drag.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        drag_start = input.Position
        drag_pos = panel.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                drag_start = nil
            end
        end)
    end
end)
VW.track(UserInputService.InputChanged:Connect(function(input)
    if drag_start and input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - drag_start
        panel.Position = UDim2.new(drag_pos.X.Scale, drag_pos.X.Offset + delta.X, drag_pos.Y.Scale, drag_pos.Y.Offset + delta.Y)
    end
end))

local tabs = Instance.new("Frame")
tabs.Size = UDim2.new(1, 0, 0, 22)
tabs.Position = UDim2.new(0, 0, 0, 28)
tabs.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
tabs.BorderSizePixel = 0
tabs.Parent = panel

local tab_layout = Instance.new("UIListLayout")
tab_layout.FillDirection = Enum.FillDirection.Horizontal
tab_layout.Padding = UDim.new(0, 2)
tab_layout.Parent = tabs

local body = Instance.new("Frame")
body.Size = UDim2.new(1, 0, 1, -80)
body.Position = UDim2.new(0, 0, 0, 50)
body.BackgroundTransparency = 1
body.Parent = panel

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -8, 0, 22)
status.Position = UDim2.new(0, 4, 1, -26)
status.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
status.BorderSizePixel = 0
status.Text = "  ready"
status.TextColor3 = Color3.fromRGB(160, 200, 160)
status.Font = Enum.Font.Code
status.TextSize = 11
status.TextXAlignment = Enum.TextXAlignment.Left
status.Parent = panel
Instance.new("UICorner", status).CornerRadius = UDim.new(0, 4)

local pages = {}
local tab_buttons = {}

local function page(section)
    if pages[section] then return pages[section] end
    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -8, 1, -8)
    scroll.Position = UDim2.new(0, 4, 0, 4)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 4
    scroll.ScrollBarImageColor3 = Color3.fromRGB(80, 80, 90)
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.Parent = body
    local layout = Instance.new("UIListLayout", scroll)
    layout.Padding = UDim.new(0, 4)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    pages[section] = scroll
    return scroll
end

local function show_page(section)
    for name, p in pairs(pages) do
        p.Visible = (name == section)
    end
    for name, btn in pairs(tab_buttons) do
        btn.BackgroundColor3 = (name == section) and Color3.fromRGB(60, 90, 150) or Color3.fromRGB(34, 34, 40)
    end
end

local function add_tab(section)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 80, 1, 0)
    btn.BackgroundColor3 = Color3.fromRGB(34, 34, 40)
    btn.BorderSizePixel = 0
    btn.Text = section
    btn.TextColor3 = Color3.fromRGB(230, 230, 230)
    btn.Font = Enum.Font.Code
    btn.TextSize = 11
    btn.Parent = tabs
    VW.track(btn.MouseButton1Click:Connect(function() show_page(section) end))
    tab_buttons[section] = btn
end

-- ============================================================
-- WIDGETS
-- ============================================================
local order = 0
local function next_ord() order = order + 1; return order end

local function make_toggle(parent, module, key, label)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 24)
    row.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
    row.BorderSizePixel = 0
    row.LayoutOrder = next_ord()
    row.Parent = parent

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -40, 1, 0)
    lbl.Position = UDim2.new(0, 8, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.TextColor3 = Color3.fromRGB(230, 230, 230)
    lbl.Font = Enum.Font.Code
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local box = Instance.new("TextButton")
    box.Size = UDim2.new(0, 24, 0, 16)
    box.Position = UDim2.new(1, -32, 0.5, -8)
    box.BorderSizePixel = 0
    box.Text = ""
    box.AutoButtonColor = false
    box.Parent = row
    Instance.new("UICorner", box).CornerRadius = UDim.new(0, 3)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 12, 0, 12)
    knob.BackgroundColor3 = Color3.fromRGB(240, 240, 240)
    knob.BorderSizePixel = 0
    knob.Parent = box
    Instance.new("UICorner", knob).CornerRadius = UDim.new(0, 6)

    local function refresh()
        local on = VW.get(module, key)
        box.BackgroundColor3 = on and Color3.fromRGB(80, 180, 100) or Color3.fromRGB(60, 60, 70)
        knob.Position = on and UDim2.new(0, 10, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
    end
    VW.track(box.MouseButton1Click:Connect(function() VW.toggle(module, key) end))
    refresh()
    VW.track(VW.on("config_changed", function(m, k) if m == module and k == key then refresh() end end))
end

local function make_slider(parent, module, key, label, min, max, step, fmt)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 40)
    row.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
    row.BorderSizePixel = 0
    row.LayoutOrder = next_ord()
    row.Parent = parent

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -60, 0, 18)
    lbl.Position = UDim2.new(0, 8, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.TextColor3 = Color3.fromRGB(230, 230, 230)
    lbl.Font = Enum.Font.Code
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local val = Instance.new("TextLabel")
    val.Size = UDim2.new(0, 52, 0, 18)
    val.Position = UDim2.new(1, -54, 0, 0)
    val.BackgroundTransparency = 1
    val.TextColor3 = Color3.fromRGB(120, 180, 255)
    val.Font = Enum.Font.Code
    val.TextSize = 12
    val.TextXAlignment = Enum.TextXAlignment.Right
    val.Parent = row

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -16, 0, 8)
    track.Position = UDim2.new(0, 8, 0, 24)
    track.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
    track.BorderSizePixel = 0
    track.Parent = row
    Instance.new("UICorner", track).CornerRadius = UDim.new(0, 4)

    local fill = Instance.new("Frame")
    fill.BackgroundColor3 = Color3.fromRGB(80, 140, 220)
    fill.BorderSizePixel = 0
    fill.Parent = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)

    local hit = Instance.new("TextButton")
    hit.Size = UDim2.new(1, 0, 0, 20)
    hit.Position = UDim2.new(0, 0, 0, 18)
    hit.BackgroundTransparency = 1
    hit.Text = ""
    hit.Parent = row

    local function fmt_val(v)
        if fmt then
            local ok, text = pcall(string.format, fmt, v)
            if ok then return text end
        end
        return tostring(v)
    end

    local function refresh()
        local v = tonumber(VW.get(module, key)) or min
        v = math.clamp(v, min, max)
        fill.Size = UDim2.new((v - min) / (max - min), 0, 1, 0)
        val.Text = fmt_val(v)
    end

    local dragging = false
    local function apply(x)
        local rel = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
        local raw = min + (max - min) * rel
        local snap = math.floor(raw / step + 0.5) * step
        VW.set(module, key, snap)
    end
    VW.track(hit.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true; apply(i.Position.X)
        end
    end))
    VW.track(UserInputService.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            apply(i.Position.X)
        end
    end))
    VW.track(UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
    refresh()
    VW.track(VW.on("config_changed", function(m, k) if m == module and k == key then refresh() end end))
end

local function make_cycle(parent, module, key, label, options)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 24)
    row.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
    row.BorderSizePixel = 0
    row.LayoutOrder = next_ord()
    row.Parent = parent

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -110, 1, 0)
    lbl.Position = UDim2.new(0, 8, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = label
    lbl.TextColor3 = Color3.fromRGB(230, 230, 230)
    lbl.Font = Enum.Font.Code
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 100, 0, 18)
    btn.Position = UDim2.new(1, -108, 0.5, -9)
    btn.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
    btn.BorderSizePixel = 0
    btn.TextColor3 = Color3.fromRGB(230, 230, 230)
    btn.Font = Enum.Font.Code
    btn.TextSize = 12
    btn.Parent = row
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 3)

    local function refresh()
        btn.Text = tostring(VW.get(module, key))
    end
    VW.track(btn.MouseButton1Click:Connect(function()
        if #options == 0 then return end
        local cur = VW.get(module, key)
        local idx = 1
        for i, v in ipairs(options) do if v == cur then idx = i; break end end
        VW.set(module, key, options[(idx % #options) + 1])
    end))
    refresh()
    VW.track(VW.on("config_changed", function(m, k) if m == module and k == key then refresh() end end))
end

local function make_keybind(parent, bind_name)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 24)
    row.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
    row.BorderSizePixel = 0
    row.LayoutOrder = next_ord()
    row.Parent = parent

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -110, 1, 0)
    lbl.Position = UDim2.new(0, 8, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = "Key: " .. bind_name
    lbl.TextColor3 = Color3.fromRGB(230, 230, 230)
    lbl.Font = Enum.Font.Code
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 100, 0, 18)
    btn.Position = UDim2.new(1, -108, 0.5, -9)
    btn.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
    btn.BorderSizePixel = 0
    btn.TextColor3 = Color3.fromRGB(230, 230, 230)
    btn.Font = Enum.Font.Code
    btn.TextSize = 12
    btn.Parent = row
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 3)

    local listening = false
    local function refresh()
        if listening then
            btn.Text = "press key..."
        else
            local kc = VW.key(bind_name)
            btn.Text = kc and kc.Name or "none"
        end
    end

    VW.track(btn.MouseButton1Click:Connect(function()
        listening = true
        refresh()
    end))

    VW.track(UserInputService.InputBegan:Connect(function(input, gp)
        if not listening then return end
        if input.UserInputType == Enum.UserInputType.Keyboard then
            VW.bind_key(bind_name, input.KeyCode)
            listening = false
            refresh()
        end
    end))
    refresh()
end

local function build_from_schema(module_name, schema)
    if not schema then return end
    local section = schema.section or module_name
    local p = page(section)
    if not tab_buttons[section] then add_tab(section) end
    for _, w in ipairs(schema.widgets or {}) do
        if w.type == "toggle" then
            make_toggle(p, module_name, w.key, w.label)
        elseif w.type == "slider" then
            make_slider(p, module_name, w.key, w.label, w.min, w.max, w.step, w.fmt)
        elseif w.type == "cycle" then
            make_cycle(p, module_name, w.key, w.label, w.options)
        elseif w.type == "keybind" then
            make_keybind(p, w.bind)
        end
    end
end

-- ============================================================
-- BUILD
-- ============================================================
VW.track(VW.on("module_registered", function(name, mod)
    if mod.schema then build_from_schema(name, mod.schema) end
end))

for _, name in ipairs(VW.module_order) do
    local mod = VW.modules[name]
    if mod.schema then build_from_schema(name, mod.schema) end
end

-- Keybind page
local kb_page = page("Keys")
add_tab("Keys")
for _, bind_name in ipairs({"aim_hold","silent_hold","trigger_hold","esp_toggle","aim_mode_cycle"}) do
    make_keybind(kb_page, bind_name)
end

-- ============================================================
-- PANEL TOGGLE + STATUS
-- ============================================================
VW.track(UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.Insert then
        panel.Visible = not panel.Visible
    end
end))

VW.track(RunService.Heartbeat:Connect(function()
    local aim = VW.modules.aim
    local aim_state = aim and aim.get_state and aim.get_state()
    local phase = aim_state and aim_state.phase or "n/a"
    local target_name = aim_state and aim_state.target and aim_state.target.Name or "-"
    local esp_count = 0
    for _, p in ipairs(Players:GetPlayers()) do
        if VW.util.is_alive(p, VW.get("visuals", "esp_team_check")) then esp_count = esp_count + 1 end
    end
    local mode = VW.get("visuals", "esp_use_native") and "native" or (VW.drawing_available() and "drawing" or "native")
    status.Text = string.format("  ESP: %s | targets: %d | aim: %s -> %s | silent hooks: %s",
        mode, esp_count, phase, target_name,
        (VW.modules.aim and VW.modules.aim.retry_hooks and next(aim_state.hook_status or {}) ~= nil) and "installed" or "?"
    )
end))

for section, _ in pairs(pages) do
    show_page(section)
    break
end

M.unload = function()
    gui:Destroy()
end

VW.register_module("gui", M)
return M
