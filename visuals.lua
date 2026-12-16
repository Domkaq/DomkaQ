-- VW visuals module: ESP, FOV circle, tracer, HUD.
-- Registers itself on VW. Widgets are declared in `schema` and auto-built by gui.lua.

local VW = _G.VW
if not VW then error("VW: load core.lua first") end

local Players = game:GetService("Players")
local LP      = Players.LocalPlayer

local M = {}

M.config = {
    esp_enabled    = true,
    esp_box        = true,
    esp_skeleton   = true,
    esp_name       = true,
    esp_health     = true,
    esp_weapon     = true,
    esp_distance   = true,
    esp_max_dist   = 1200,
    esp_team_check = true,

    fov_circle        = true,
    fov_radius        = 140,
    fov_color         = {255, 255, 255},

    tracer_enabled    = true,
    tracer_color      = {255, 80, 80},
    tracer_width      = 1.5,
    tracer_from       = "camera",      -- "camera" | "muzzle"

    hud_enabled       = true,
}

M.schema = {
    section = "Visuals",
    widgets = {
        {type="toggle", key="esp_enabled",    label="ESP enabled"},
        {type="toggle", key="esp_box",        label="Box"},
        {type="toggle", key="esp_skeleton",   label="Skeleton"},
        {type="toggle", key="esp_name",       label="Name"},
        {type="toggle", key="esp_health",     label="Health"},
        {type="toggle", key="esp_weapon",     label="Weapon"},
        {type="toggle", key="esp_distance",   label="Distance"},
        {type="toggle", key="esp_team_check", label="Team check"},
        {type="toggle", key="tracer_enabled", label="Tracer"},
        {type="toggle", key="fov_circle",     label="FOV circle"},
        {type="slider", key="fov_radius",     label="FOV radius", min=30,  max=400,  step=5,  fmt="%d°"},
        {type="slider", key="esp_max_dist",   label="Max ESP dist", min=50,  max=3000, step=50, fmt="%dm"},
        {type="slider", key="tracer_width",   label="Tracer width", min=0.5, max=5,    step=0.5, fmt="%.1f"},
        {type="cycle",  key="tracer_from",    label="Tracer from", options={"camera","muzzle"}},
    },
}

-- ============================================================
-- STATE
-- ============================================================
local buckets = {}      -- [player] = bucket
local tracers = {}      -- {from,to,t,drawing}
local native_buckets = {} -- Roblox-native fallback when Drawing is unavailable

local function rgb(values, fallback)
    values = type(values) == "table" and values or fallback
    return Color3.fromRGB(
        math.clamp(tonumber(values[1]) or 255, 0, 255),
        math.clamp(tonumber(values[2]) or 255, 0, 255),
        math.clamp(tonumber(values[3]) or 255, 0, 255)
    )
end

-- ============================================================
-- BUCKET
-- ============================================================
local function new_bucket(player)
    local b = {
        player   = player,
        box      = VW.new_drawing("esp_box_"..player.Name,      "Square", {Thickness=1}),
        healthbg = VW.new_drawing("esp_hbg_"..player.Name,      "Square", {Thickness=1}),
        health   = VW.new_drawing("esp_h_"..player.Name,        "Square", {Thickness=0}),
        name     = VW.new_drawing("esp_name_"..player.Name,     "Text",   {Size=13, Center=true, Outline=true}),
        dist     = VW.new_drawing("esp_dist_"..player.Name,     "Text",   {Size=12, Center=true, Outline=true}),
        weapon   = VW.new_drawing("esp_wp_"..player.Name,       "Text",   {Size=12, Center=true, Outline=true}),
        tracer   = VW.new_drawing("esp_tr_"..player.Name,       "Line",   {Thickness=1.5}),
        skeleton = {},     -- [i] = Line
    }
    buckets[player] = b
    return b
end

local function free_bucket(player)
    local b = buckets[player]
    if b then
        VW.free_drawing_prefix("esp_box_"..player.Name)
        VW.free_drawing_prefix("esp_hbg_"..player.Name)
        VW.free_drawing_prefix("esp_h_"..player.Name)
        VW.free_drawing_prefix("esp_name_"..player.Name)
        VW.free_drawing_prefix("esp_dist_"..player.Name)
        VW.free_drawing_prefix("esp_wp_"..player.Name)
        VW.free_drawing_prefix("esp_tr_"..player.Name)
        VW.free_drawing_prefix("esp_sk_"..player.Name.."_")
        buckets[player] = nil
    end
    local native = native_buckets[player]
    if native then
        if native.highlight then pcall(function() native.highlight:Destroy() end) end
        if native.gui then pcall(function() native.gui:Destroy() end) end
        native_buckets[player] = nil
    end
end

local function free_native_bucket(player)
    local native = native_buckets[player]
    if not native then return end
    if native.highlight then pcall(function() native.highlight:Destroy() end) end
    if native.gui then pcall(function() native.gui:Destroy() end) end
    native_buckets[player] = nil
end

local function draw_native_player(player)
    local cfg = VW.config.visuals
    if not cfg.esp_enabled or not VW.util.is_alive(player, cfg.esp_team_check) then
        free_native_bucket(player)
        return
    end

    local char = player.Character
    local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("UpperTorso"))
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local camera = VW.util.camera()
    if not char or not head or not root or not camera then
        free_native_bucket(player)
        return
    end

    local distance = (camera.CFrame.Position - head.Position).Magnitude
    if distance > (tonumber(cfg.esp_max_dist) or 1200) then
        free_native_bucket(player)
        return
    end

    local native = native_buckets[player]
    if not native or native.character ~= char then
        free_native_bucket(player)
        local highlight = Instance.new("Highlight")
        highlight.Name = "VW_ESP_Highlight_" .. player.UserId
        highlight.Adornee = char
        highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        highlight.FillTransparency = 0.78
        highlight.OutlineTransparency = 0
        highlight.Parent = char

        local gui = Instance.new("BillboardGui")
        gui.Name = "VW_ESP_Label_" .. player.UserId
        gui.Adornee = head
        gui.Size = UDim2.fromOffset(220, 48)
        gui.StudsOffset = Vector3.new(0, 3.2, 0)
        gui.AlwaysOnTop = true
        gui.ResetOnSpawn = false
        gui.Parent = LP:FindFirstChildOfClass("PlayerGui") or LP:WaitForChild("PlayerGui")

        local label = Instance.new("TextLabel")
        label.BackgroundTransparency = 1
        label.Size = UDim2.fromScale(1, 1)
        label.Font = Enum.Font.Code
        label.TextSize = 13
        label.TextColor3 = Color3.fromRGB(255, 255, 255)
        label.TextStrokeTransparency = 0
        label.TextWrapped = true
        label.Parent = gui

        native = {character = char, highlight = highlight, gui = gui, label = label}
        native_buckets[player] = native
    end

    local color = rgb(cfg.fov_color, {255, 255, 255})
    native.highlight.Enabled = cfg.esp_box or cfg.esp_skeleton or cfg.esp_name
    native.highlight.FillColor = color
    native.highlight.OutlineColor = color
    native.label.Visible = cfg.esp_name or cfg.esp_health or cfg.esp_weapon or cfg.esp_distance

    local hum = VW.util.get_humanoid(char)
    local parts = {}
    if cfg.esp_name then table.insert(parts, player.DisplayName .. " (@" .. player.Name .. ")") end
    if cfg.esp_health and hum then table.insert(parts, string.format("HP: %d/%d", hum.Health, hum.MaxHealth)) end
    if cfg.esp_weapon then
        local tool = VW.util.equipped_tool(player)
        if tool then table.insert(parts, "[" .. tool.Name .. "]") end
    end
    if cfg.esp_distance then table.insert(parts, string.format("%dm", math.floor(distance / 3))) end
    native.label.Text = table.concat(parts, "\n")
end

-- ============================================================
-- SKELETON PAIRS
-- ============================================================
local function skeleton_pairs(char)
    local function find(names)
        for _, n in ipairs(names) do
            local p = char:FindFirstChild(n)
            if p and p:IsA("BasePart") then return p end
        end
    end
    local head = find({"Head"})
    local ut   = find({"UpperTorso"})
    local lt   = find({"LowerTorso"})
    local torso = find({"Torso"}) or ut
    local hrp  = find({"HumanoidRootPart"})
    local la   = find({"Left Arm"})  or find({"LeftUpperArm"})
    local ra   = find({"Right Arm"}) or find({"RightUpperArm"})
    local ll   = find({"Left Leg"})  or find({"LeftUpperLeg"})
    local rl   = find({"Right Leg"}) or find({"RightUpperLeg"})
    local pairs_ = {}
    local function add(a, b) if a and b then table.insert(pairs_, {a, b}) end end
    add(head, ut or torso)
    add(ut or torso, lt or hrp)
    add(ut or torso, la)
    add(ut or torso, ra)
    add(lt or hrp, ll)
    add(lt or hrp, rl)
    return pairs_
end

-- ============================================================
-- RENDER
-- ============================================================
local function draw_player(player)
    local cfg = VW.config.visuals

    if not VW.capabilities or not VW.capabilities.drawing then
        draw_native_player(player)
        return
    end

    -- Drawing is an optional executor capability. If it is unavailable,
    -- leave the player state untouched and keep the rest of the overlay alive.
    if not VW.capabilities or not VW.capabilities.drawing then return end

    if not cfg.esp_enabled then free_bucket(player); return end
    if not VW.util.is_alive(player, cfg.esp_team_check) then free_bucket(player); return end

    local char = player.Character
    local head = char:FindFirstChild("Head") or char:FindFirstChild("UpperTorso")
    local hrp  = char:FindFirstChild("HumanoidRootPart")
    if not head or not hrp then free_bucket(player); return end

    local head_pos = head.Position + Vector3.new(0, 0.5, 0)
    local foot_pos = Vector3.new(hrp.Position.X, hrp.Position.Y - 3, hrp.Position.Z)
    local s_head, on1, _ = VW.util.world_to_screen(head_pos)
    local s_foot, on2, _ = VW.util.world_to_screen(foot_pos)
    if not on1 and not on2 then free_bucket(player); return end

    local dist = (VW.util.camera().CFrame.Position - head_pos).Magnitude
    if dist > cfg.esp_max_dist then free_bucket(player); return end

    local b = buckets[player] or new_bucket(player)
    if not b or not b.box or not b.healthbg or not b.health or not b.name or not b.weapon or not b.dist or not b.tracer then
        free_bucket(player)
        return
    end
    local hum = VW.util.get_humanoid(char)

    local box_h = math.max(math.abs(s_foot.Y - s_head.Y), 8)
    local box_w = box_h * 0.55
    local cx = s_head.X
    local cy = (s_head.Y + s_foot.Y) / 2
    local col = Color3.fromRGB(cfg.fov_color[1], cfg.fov_color[2], cfg.fov_color[3])

    -- box
    b.box.Visible = cfg.esp_box
    if cfg.esp_box then
        b.box.Size = Vector2.new(box_w, box_h)
        b.box.Position = Vector2.new(cx - box_w/2, cy - box_h/2)
        b.box.Color = col
        b.box.Thickness = 1
    end

    -- health
    b.healthbg.Visible = cfg.esp_health
    b.health.Visible   = cfg.esp_health
    if cfg.esp_health and hum then
        local frac = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
        local bar_w = 3
        local bar_h = box_h
        local bar_x = cx - box_w/2 - bar_w - 2
        local bar_y = cy - box_h/2
        b.healthbg.Size = Vector2.new(bar_w, bar_h)
        b.healthbg.Position = Vector2.new(bar_x, bar_y)
        b.healthbg.Color = Color3.fromRGB(0, 0, 0)
        b.healthbg.Thickness = 1
        b.health.Size = Vector2.new(bar_w - 2, (bar_h - 2) * frac)
        b.health.Position = Vector2.new(bar_x + 1, bar_y + (bar_h - 2) * (1 - frac) + 1)
        b.health.Color = Color3.fromRGB(math.floor(255*(1-frac)), math.floor(255*frac), 0)
    end

    -- name
    b.name.Visible = cfg.esp_name
    if cfg.esp_name then
        b.name.Text = player.DisplayName .. " (@" .. player.Name .. ")"
        b.name.Position = Vector2.new(cx, cy - box_h/2 - 16)
        b.name.Color = Color3.fromRGB(255, 255, 255)
    end

    -- weapon
    b.weapon.Visible = cfg.esp_weapon
    if cfg.esp_weapon then
        local tool = VW.util.equipped_tool(player)
        b.weapon.Text = tool and ("[" .. tool.Name .. "]") or ""
        b.weapon.Position = Vector2.new(cx, cy + box_h/2 + 8)
        b.weapon.Color = Color3.fromRGB(255, 220, 100)
    end

    -- distance
    b.dist.Visible = cfg.esp_distance
    if cfg.esp_distance then
        b.dist.Text = string.format("%d m", math.floor(dist / 3))
        b.dist.Position = Vector2.new(cx, cy + box_h/2 + 22)
        b.dist.Color = Color3.fromRGB(200, 200, 200)
    end

    -- skeleton
    if cfg.esp_skeleton then
        local prs = skeleton_pairs(char)
        for i, pr in ipairs(prs) do
            local l = b.skeleton[i]
            if not l then
                l = VW.new_drawing("esp_sk_"..player.Name.."_"..i, "Line", {Thickness=1})
                b.skeleton[i] = l
            end
            if l then
                local p1, ok1 = VW.util.world_to_screen(pr[1].Position)
                local p2, ok2 = VW.util.world_to_screen(pr[2].Position)
                l.Visible = ok1 and ok2
                if ok1 and ok2 then
                    l.From = p1
                    l.To = p2
                    l.Color = Color3.fromRGB(255, 255, 255)
                end
            end
        end
        for i = #prs + 1, #b.skeleton do
            if b.skeleton[i] then b.skeleton[i].Visible = false end
        end
    else
        for _, l in pairs(b.skeleton) do if l then l.Visible = false end end
    end

    -- tracer
    b.tracer.Visible = cfg.tracer_enabled
    if cfg.tracer_enabled then
        local from
        if cfg.tracer_from == "muzzle" then
            from = VW.util.camera().CFrame.Position + VW.util.camera().CFrame.LookVector * 1.5
        else
            from = VW.util.screen_center()
        end
        b.tracer.From = from
        b.tracer.To = Vector2.new(cx, cy)
        b.tracer.Color = Color3.fromRGB(cfg.tracer_color[1], cfg.tracer_color[2], cfg.tracer_color[3])
        b.tracer.Thickness = cfg.tracer_width
    end
end

local function draw_fov_circle()
    local cfg = VW.config.visuals
    local c = VW.drawing["fov_circle"]
    if not c then
        c = VW.new_drawing("fov_circle", "Circle", {Thickness=1.5, Filled=false, NumSides=64})
    end
    if not c then return end
    c.Visible = cfg.fov_circle and cfg.esp_enabled
    c.Position = VW.util.screen_center()
    c.Radius = VW.util.fov_pixels(cfg.fov_radius)
    c.Color = Color3.fromRGB(cfg.fov_color[1], cfg.fov_color[2], cfg.fov_color[3])
    c.Thickness = 1.5
end

function M.render()
    if not VW.util.camera() or not VW.capabilities or not VW.capabilities.drawing then return end
    draw_fov_circle()
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LP then draw_player(player) end
    end
end

function M.unload()
    for player, _ in pairs(buckets) do free_bucket(player) end
    for player, _ in pairs(native_buckets) do free_native_bucket(player) end
    buckets = {}
    native_buckets = {}
    VW.free_drawing_prefix("fov_circle")
    VW.free_drawing_prefix("esp_")
end

VW.track(Players.PlayerRemoving:Connect(function(p) free_bucket(p) end))

-- ============================================================
-- KEYBINDS
-- ============================================================
VW.bind_key("esp_toggle", Enum.KeyCode.F1)
VW.on("key", function(name)
    if name == "esp_toggle" then VW.toggle("visuals", "esp_enabled") end
end)

VW.register_module("visuals", M)
return M
