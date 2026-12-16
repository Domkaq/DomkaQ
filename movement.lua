-- VW movement module: client-side Krunker-style acceleration and bunny-hop.
-- Uses VW's shared config, keybind, lifecycle and Heartbeat systems.

local VW = _G.VW
if not VW then error("VW: load core.lua first") end

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local LP = Players.LocalPlayer

local M = {}

M.config = {
    enabled = true,
    auto_bhop = true,
    ground_speed = 24,
    air_speed = 18,
    max_speed = 34,
    jump_power = 50,
    strafe_accel = 22,
    air_accel = 18,
    ground_accel = 14,
    friction = 10,
    coyote_time = 0.12,
    jump_buffer = 0.10,
    air_control = 1.0,
    bhop_strength = 1.0,
}

M.schema = {
    section = "Movement",
    widgets = {
        {type="toggle", key="enabled", label="Movement enabled"},
        {type="toggle", key="auto_bhop", label="Auto bhop"},
        {type="slider", key="ground_speed", label="Ground speed", min=8, max=80, step=1, fmt="%d"},
        {type="slider", key="air_speed", label="Air speed", min=0, max=80, step=1, fmt="%d"},
        {type="slider", key="max_speed", label="Max speed", min=10, max=120, step=1, fmt="%d"},
        {type="slider", key="jump_power", label="Jump power", min=20, max=120, step=1, fmt="%d"},
        {type="slider", key="strafe_accel", label="Strafe accel", min=0, max=60, step=1, fmt="%d"},
        {type="slider", key="air_accel", label="Air accel", min=0, max=60, step=1, fmt="%d"},
        {type="slider", key="ground_accel", label="Ground accel", min=0, max=60, step=1, fmt="%d"},
        {type="slider", key="friction", label="Friction", min=0, max=30, step=0.5, fmt="%.1f"},
        {type="slider", key="coyote_time", label="Coyote time", min=0, max=0.3, step=0.01, fmt="%.2f"},
        {type="slider", key="jump_buffer", label="Jump buffer", min=0, max=0.3, step=0.01, fmt="%.2f"},
        {type="slider", key="air_control", label="Air control", min=0, max=2, step=0.05, fmt="%.2f"},
        {type="slider", key="bhop_strength", label="Bhop strength", min=0.5, max=2, step=0.05, fmt="%.2f"},
    },
}

local character, humanoid, root_part
local jump_held = false
local jump_pressed_at = -math.huge
local last_grounded_at = -math.huge
local initialized = false

local function value(key, fallback)
    local v = VW.get("movement", key)
    if v == nil then v = M.config[key] end
    v = tonumber(v) or fallback
    return v
end

local function flag(key, fallback)
    local v = VW.get("movement", key)
    if v == nil then v = M.config[key] end
    if type(v) == "boolean" then return v end
    if v == nil then return fallback end
    return tonumber(v) ~= 0
end

local function horizontal(v)
    return Vector3.new(v.X, 0, v.Z)
end

local function with_horizontal(v, h)
    return Vector3.new(h.X, v.Y, h.Z)
end

local function clamp_dt(dt)
    return math.clamp(tonumber(dt) or (1 / 60), 0, 0.1)
end

local function bind_character(char)
    character = char
    humanoid = char and char:FindFirstChildOfClass("Humanoid")
    root_part = char and char:FindFirstChild("HumanoidRootPart")
    jump_pressed_at = -math.huge
    last_grounded_at = -math.huge
    if humanoid then
        humanoid.UseJumpPower = true
        humanoid.JumpPower = value("jump_power", 50)
    end
end

local function accelerate(velocity, wish_dir, wish_speed, accel, dt)
    if wish_dir.Magnitude <= 0.001 then return velocity end
    local current = horizontal(velocity)
    local along = current:Dot(wish_dir)
    local add_speed = wish_speed - along
    if add_speed <= 0 then return velocity end
    local accel_speed = math.min(math.max(accel, 0) * math.max(wish_speed, 0) * dt, add_speed)
    return with_horizontal(velocity, current + wish_dir * accel_speed)
end

local function apply_friction(velocity, dt)
    local h = horizontal(velocity)
    local current_speed = h.Magnitude
    if current_speed <= 0.001 then return with_horizontal(velocity, Vector3.zero) end
    local new_speed = math.max(current_speed - current_speed * value("friction", 10) * dt, 0)
    return with_horizontal(velocity, h * (new_speed / current_speed))
end

local function clamp_horizontal(velocity)
    local h = horizontal(velocity)
    local max_speed = math.max(value("max_speed", 34), 0)
    if h.Magnitude <= max_speed or h.Magnitude <= 0.001 then return velocity end
    return with_horizontal(velocity, h.Unit * max_speed)
end

local function wish_direction()
    if not humanoid then return Vector3.zero end
    local direction = humanoid.MoveDirection
    return direction.Magnitude > 0.05 and direction.Unit or Vector3.zero
end

local function should_jump(now, grounded)
    local buffered = now - jump_pressed_at <= math.max(value("jump_buffer", 0.1), 0)
    local coyote = now - last_grounded_at <= math.max(value("coyote_time", 0.12), 0)
    local auto = flag("auto_bhop", true) and jump_held and grounded
    return (buffered and coyote) or auto
end

local function do_jump()
    if not humanoid or not root_part then return end
    humanoid.Jump = true
    local velocity = root_part.AssemblyLinearVelocity
    local jump_velocity = value("jump_power", 50) * value("bhop_strength", 1)
    root_part.AssemblyLinearVelocity = Vector3.new(velocity.X, math.max(velocity.Y, jump_velocity), velocity.Z)
end

local function update(dt)
    if not flag("enabled", true) then return end
    if not humanoid or not root_part or not root_part.Parent then return end
    if humanoid.Health <= 0 then return end

    dt = clamp_dt(dt)
    humanoid.UseJumpPower = true
    humanoid.JumpPower = value("jump_power", 50)

    local now = os.clock()
    local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
    if grounded then last_grounded_at = now end

    local velocity = root_part.AssemblyLinearVelocity
    local wish_dir = wish_direction()

    if grounded then
        velocity = apply_friction(velocity, dt)
        velocity = accelerate(velocity, wish_dir, value("ground_speed", 24), value("ground_accel", 14), dt)
        if should_jump(now, true) then
            jump_pressed_at = -math.huge
            do_jump()
            velocity = root_part.AssemblyLinearVelocity
        end
    else
        local air_speed = value("air_speed", 18)
        local air_accel = value("air_accel", 18) * value("air_control", 1)
        velocity = accelerate(velocity, wish_dir, air_speed, air_accel, dt)
        velocity = accelerate(velocity, wish_dir, air_speed, value("strafe_accel", 22) * 0.25, dt)
    end

    root_part.AssemblyLinearVelocity = clamp_horizontal(velocity)
end

function M.init()
    if initialized then return end
    initialized = true
    VW.bind_key("movement_toggle", Enum.KeyCode.RightShift)
    VW.track(UserInputService.InputBegan:Connect(function(input, processed)
        if processed then return end
        if input.KeyCode == Enum.KeyCode.Space then
            jump_held = true
            jump_pressed_at = os.clock()
        end
    end))
    VW.track(UserInputService.InputEnded:Connect(function(input)
        if input.KeyCode == Enum.KeyCode.Space then jump_held = false end
    end))
    VW.track(VW.on("key", function(name)
        if name == "movement_toggle" then VW.toggle("movement", "enabled") end
    end))
    VW.track(LP.CharacterAdded:Connect(bind_character))
    if LP.Character then bind_character(LP.Character) end
end

function M.tick(dt)
    update(dt)
end

function M.unload()
    initialized = false
    character, humanoid, root_part = nil, nil, nil
    jump_held = false
end

VW.register_module("movement", M)
return M
