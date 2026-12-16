-- VW Core: config, registry, events, drawing wrapper, util, keybind system.
-- Loaded first. Exposes _G.VW.

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace        = game:GetService("Workspace")
local CoreGui          = game:GetService("CoreGui")

local LP = Players.LocalPlayer

local VW = {
    version      = "3.0.0",
    modules      = {},
    module_order = {},
    config       = {},
    events       = {},
    drawing      = {},
    keys         = {},
    key_state    = {},     -- [name] = bool, held via InputBegan/InputEnded
    _listeners   = {},
    _tasks       = {},
    _errors      = {},
    _state       = "created",
    _drawing_ok  = nil,    -- cached after first probe
}

_G.VW = VW

-- ============================================================
-- EVENTS
-- ============================================================
function VW.on(event, cb)
    if type(cb) ~= "function" then return function() end end
    VW.events[event] = VW.events[event] or {}
    table.insert(VW.events[event], cb)
    local active = true
    local disconnect = function()
        if not active then return end
        active = false
        local list = VW.events[event]
        if not list then return end
        for i = #list, 1, -1 do
            if list[i] == cb then table.remove(list, i) end
        end
    end
    table.insert(VW._listeners, disconnect)
    return disconnect
end

function VW.track(connection)
    if connection then table.insert(VW._listeners, connection) end
    return connection
end

function VW.track_task(thread)
    if thread then table.insert(VW._tasks, thread) end
    return thread
end

function VW.log(scope, message)
    warn("VW [" .. tostring(scope) .. "]: " .. tostring(message))
end

local function resolve_global(name)
    local value = rawget(_G, name)
    if value ~= nil then return value end

    local ok_genv, genv = pcall(function()
        if type(getgenv) == "function" then return getgenv() end
        return nil
    end)
    if ok_genv and type(genv) == "table" and genv[name] ~= nil then
        return genv[name]
    end

    local ok_env, env = pcall(function()
        if type(getfenv) == "function" then return getfenv(0) end
        return nil
    end)
    if ok_env and type(env) == "table" and env[name] ~= nil then
        return env[name]
    end

    for _, ns_name in ipairs({"syn", "synapse", "ScriptWare", "krnl", "fluxus"}) do
        local ok_ns, ns = pcall(function() return rawget(_G, ns_name) end)
        if ok_ns and type(ns) == "table" and ns[name] ~= nil then
            return ns[name]
        end
    end

    return nil
end

VW.resolve_global = resolve_global

VW.capabilities = {
    drawing        = resolve_global("Drawing") ~= nil,
    hookfunction   = type(resolve_global("hookfunction")) == "function",
    hookmetamethod = type(resolve_global("hookmetamethod")) == "function",
    task           = type(resolve_global("task")) == "table",
}

function VW.safe_hook(original, replacement)
    if type(original) ~= "function" or type(replacement) ~= "function" then return false end
    local hook_api = resolve_global("hookfunction")
    if type(hook_api) ~= "function" then return false end
    local ok = pcall(hook_api, original, replacement)
    return ok
end

local function safe_call(scope, fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then
        local key = tostring(scope) .. ":" .. tostring(result)
        if not VW._errors[key] then
            VW._errors[key] = true
            VW.log(scope, result)
        end
    end
    return ok, result
end

function VW.emit(event, ...)
    local list = VW.events[event]
    if not list then return end
    local snapshot = {}
    for i, cb in ipairs(list) do snapshot[i] = cb end
    for _, cb in ipairs(snapshot) do
        safe_call("event:" .. event, cb, ...)
    end
end

-- ============================================================
-- CONFIG
-- ============================================================
function VW.define_config(module, defaults)
    VW.config[module] = VW.config[module] or {}
    for k, v in pairs(defaults) do
        if VW.config[module][k] == nil then
            VW.config[module][k] = v
        end
    end
end

function VW.get(module, key)
    return VW.config[module] and VW.config[module][key]
end

function VW.set(module, key, value)
    VW.config[module] = VW.config[module] or {}
    VW.config[module][key] = value
    VW.emit("config_changed", module, key, value)
end

function VW.toggle(module, key)
    VW.set(module, key, not VW.get(module, key))
end

-- ============================================================
-- MODULE REGISTRY
-- ============================================================
function VW.register_module(name, mod)
    if type(name) ~= "string" or name == "" or type(mod) ~= "table" then
        VW.log("registry", "invalid module registration")
        return false
    end
    if VW.modules[name] then
        VW.log("registry", "module already registered: " .. name)
        return false
    end
    VW.modules[name] = mod
    table.insert(VW.module_order, name)
    if mod.config then VW.define_config(name, mod.config) end
    if mod.init then
        safe_call("init:" .. name, mod.init, VW)
    end
    VW.emit("module_registered", name, mod)
    return true
end

-- ============================================================
-- DRAWING PROBE
-- ============================================================
function VW.drawing_available()
    if VW._drawing_ok ~= nil then return VW._drawing_ok end
    local api = resolve_global("Drawing")
    if type(api) ~= "table" or type(api.new) ~= "function" then
        VW._drawing_ok = false
        return false
    end
    local ok, obj = pcall(api.new, "Square")
    if not ok or not obj then
        VW._drawing_ok = false
        return false
    end
    pcall(function() obj.Visible = false end)
    pcall(function() if obj.Remove then obj.Remove() end end)
    VW._drawing_ok = true
    return true
end

-- ============================================================
-- DRAWING WRAPPER
-- ============================================================
function VW.new_drawing(id, class, props)
    if not VW.drawing_available() then return nil end
    local api = resolve_global("Drawing")
    if not api or type(api.new) ~= "function" then return nil end
    if type(id) ~= "string" or id == "" then return nil end
    VW.free_drawing(id)
    local ok, obj = pcall(api.new, class)
    if not ok or not obj then return nil end
    for k, v in pairs(props or {}) do pcall(function() obj[k] = v end) end
    pcall(function() obj.Visible = true end)
    VW.drawing[id] = obj
    return obj
end

function VW.free_drawing(id)
    local d = VW.drawing[id]
    if d and d.Remove then pcall(d.Remove, d) end
    VW.drawing[id] = nil
end

function VW.free_drawing_prefix(prefix)
    for id, d in pairs(VW.drawing) do
        if string.sub(id, 1, #prefix) == prefix then
            if d and d.Remove then pcall(d.Remove, d) end
            VW.drawing[id] = nil
        end
    end
end

-- ============================================================
-- UTIL
-- ============================================================
VW.util = {}

function VW.util.world_to_screen(pos)
    local cam = Workspace.CurrentCamera
    if not cam then return Vector2.new(), false, 0 end
    local v, on = cam:WorldToViewportPoint(pos)
    return Vector2.new(v.X, v.Y), on, v.Z
end

function VW.util.camera()
    return Workspace.CurrentCamera
end

function VW.util.viewport()
    local cam = Workspace.CurrentCamera
    return cam and cam.ViewportSize or Vector2.new(1920, 1080)
end

function VW.util.screen_center()
    local v = VW.util.viewport()
    return Vector2.new(v.X / 2, v.Y / 2)
end

function VW.util.fov_pixels(fov_deg)
    local cam = Workspace.CurrentCamera
    if not cam then return 0 end
    local vp = cam.ViewportSize
    fov_deg = math.clamp(tonumber(fov_deg) or 0, 0.1, 179)
    local camera_fov = math.clamp(tonumber(cam.FieldOfView) or 70, 0.1, 179)
    return (vp.Y / 2) * math.tan(math.rad(fov_deg) / 2) / math.tan(math.rad(camera_fov) / 2)
end

function VW.util.get_humanoid(char)
    return char and char:FindFirstChildOfClass("Humanoid")
end

function VW.util.get_part(char, name)
    return char and (char:FindFirstChild(name) or char:FindFirstChild("HumanoidRootPart"))
end

function VW.util.is_alive(player, team_check)
    if player == LP then return false end
    local char = player.Character
    if not char then return false end
    local hum = VW.util.get_humanoid(char)
    if not hum or hum.Health <= 0 then return false end
    if team_check then
        if player.Team and LP.Team and player.Team == LP.Team then return false end
        if player.TeamColor and LP.TeamColor and player.TeamColor == LP.TeamColor then return false end
    end
    return true
end

function VW.util.ray_visible(from_pos, to_pos, ignore_char)
    local origin = from_pos or (VW.util.camera() and VW.util.camera().CFrame.Position)
    if not origin then return false end
    local dir = to_pos - origin
    if dir.Magnitude < 0.1 then return true end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ignored = {LP.Character}
    if ignore_char and ignore_char ~= LP.Character then table.insert(ignored, ignore_char) end
    params.FilterDescendantsInstances = ignored
    local hit = Workspace:Raycast(origin, dir.Unit * dir.Magnitude, params)
    return hit == nil
end

function VW.util.equipped_tool(player)
    local char = player.Character
    if not char then return nil end
    return char:FindFirstChildOfClass("Tool")
end

function VW.util.scan_remotes()
    local out = {}
    local rs = game:GetService("ReplicatedStorage")
    local function add_tree(node)
        if not node then return end
        for _, c in ipairs(node:GetChildren()) do
            if c:IsA("RemoteEvent") or c:IsA("RemoteFunction") or c:IsA("UnreliableRemoteEvent") then
                out[c.Name] = c
            elseif c:IsA("Folder") then
                add_tree(c)
            end
        end
    end
    local roots = {
        rs:FindFirstChild("Voxel") and rs.Voxel:FindFirstChild("Remotes"),
        rs:FindFirstChild("Vehicles") and rs.Vehicles:FindFirstChild("Remotes"),
        rs:FindFirstChild("Game") and rs.Game:FindFirstChild("Remotes"),
        rs:FindFirstChild("Game") and rs.Game:FindFirstChild("FieldGunRemotes"),
        rs:FindFirstChild("Game") and rs.Game:FindFirstChild("EmplacementRemotes"),
        rs:FindFirstChild("CmdrClient"),
    }
    for _, r in ipairs(roots) do add_tree(r) end
    return out
end

VW.remotes = VW.util.scan_remotes()

function VW.rescan_remotes()
    VW.remotes = VW.util.scan_remotes()
    VW.emit("remotes_rescanned")
    return VW.remotes
end

-- ============================================================
-- KEYBINDS (hold-tracker via InputBegan/InputEnded)
-- ============================================================
function VW.bind_key(name, keycode)
    VW.keys[name] = keycode
    VW.key_state[name] = VW.key_state[name] or false
    VW.emit("keybind_changed", name, keycode)
end

function VW.key(name)
    return VW.keys[name]
end

function VW.key_down(name)
    if VW.key_state[name] ~= nil then
        return VW.key_state[name]
    end
    local kc = VW.keys[name]
    return kc and UserInputService:IsKeyDown(kc) or false
end

VW.track(UserInputService.InputBegan:Connect(function(input, gp)
    for name, kc in pairs(VW.keys) do
        if input.KeyCode == kc then
            VW.key_state[name] = true
            if not gp then VW.emit("key", name, input) end
            VW.emit("key_down", name, input)
        end
    end
end))

VW.track(UserInputService.InputEnded:Connect(function(input, gp)
    for name, kc in pairs(VW.keys) do
        if input.KeyCode == kc then
            VW.key_state[name] = false
            VW.emit("key_up", name, input)
        end
    end
end))

-- ============================================================
-- TICK LOOP
-- ============================================================
local render_conn, heartbeat_conn

local function rescan_later()
    if next(VW.remotes) == nil then
        task.delay(3, function()
            if VW._state ~= "running" then return end
            VW.rescan_remotes()
            local aim = VW.modules.aim
            if aim and aim.retry_hooks then pcall(aim.retry_hooks) end
            local exploits = VW.modules.exploits
            if exploits and exploits.retry_hooks then pcall(exploits.retry_hooks) end
        end)
    end
end

function VW.boot()
    if VW._state == "running" then return false end
    if VW._state == "unloading" or VW._state == "unloaded" then return false end
    VW._state = "running"

    VW.rescan_remotes()
    VW.drawing_available()

    render_conn = RunService.RenderStepped:Connect(function(dt)
        for _, name in ipairs(VW.module_order) do
            local m = VW.modules[name]
            if m.render then
                safe_call("render:" .. name, m.render, dt)
            end
        end
    end)
    heartbeat_conn = RunService.Heartbeat:Connect(function(dt)
        for _, name in ipairs(VW.module_order) do
            local m = VW.modules[name]
            if m.tick then
                safe_call("tick:" .. name, m.tick, dt)
            end
        end
    end)

    rescan_later()
    VW.emit("booted")
    return true
end

function VW.unload()
    if VW._state == "unloading" or VW._state == "unloaded" then return false end
    VW._state = "unloading"
    if render_conn then render_conn:Disconnect() end
    if heartbeat_conn then heartbeat_conn:Disconnect() end
    for _, name in ipairs(VW.module_order) do
        local m = VW.modules[name]
        if m.unload then safe_call("unload:" .. name, m.unload) end
    end
    for _, connection in ipairs(VW._listeners) do
        pcall(function()
            if type(connection) == "function" then
                connection()
            elseif connection.Disconnect then
                connection:Disconnect()
            end
        end)
    end
    VW._listeners = {}
    for _, thread in ipairs(VW._tasks) do
        pcall(function() if task and task.cancel then task.cancel(thread) end end)
    end
    VW._tasks = {}
    for id, _ in pairs(VW.drawing) do VW.free_drawing(id) end
    VW.emit("unloaded")
    VW._state = "unloaded"
    _G.VW = nil
    return true
end

VW.LP = LP
