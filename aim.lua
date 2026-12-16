-- VW aim module: aimbot (smooth / rage), silent aim (remote hook), triggerbot, prediction.

local VW = _G.VW
if not VW then error("VW: load core.lua first") end

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LP               = Players.LocalPlayer

local M = {}

M.config = {
    aim_enabled       = true,
    aim_mode          = "smooth",       -- smooth | rage | silent
    aim_bone          = "Head",
    aim_smooth        = 0.22,
    aim_fov           = 140,
    aim_visible_only  = true,
    aim_prediction    = true,
    aim_prediction_scale = 1.0,

    silent_enabled    = true,
    silent_bone       = "Head",
    silent_remotes    = {
        "FireRifle","FirePistol","FireSniper","FireSMG","FireLMG","FireDMR",
        "FireShotgun","FireHandCannon","FireAA","FireFlame","FireRocket",
        "GroundFire","FieldGunFire","EmplacementFire","TankFire","TankShot",
        "HeliFire","HeliDoorFire","MeleeSwing","KnifeHit","Punch","ShovelDig"
    },

    trigger_enabled   = true,
    trigger_delay_ms  = 30,
    trigger_range     = 800,
    trigger_fov        = 35,

    target_lock_enabled = true,
    target_lock_grace_ms = 180,
    target_switch_margin = 0.12,
    target_screen_weight = 0.70,
    target_distance_weight = 0.30,
    aim_max_distance = 1200,

    prediction_mode = "adaptive", -- off | fixed | adaptive
    projectile_speed = 300,
    latency_ms = 0,
    max_prediction = 0.35,

    humanized_smoothing = false,
    max_turn_rate = 12,
}

M.schema = {
    section = "Aim",
    widgets = {
        {type="toggle", key="aim_enabled",    label="Aim enabled"},
        {type="cycle",  key="aim_mode",       label="Aim mode", options={"smooth","rage","silent"}},
        {type="cycle",  key="aim_bone",       label="Aim bone", options={"Head","UpperTorso","HumanoidRootPart"}},
        {type="toggle", key="aim_visible_only", label="Visible only"},
        {type="toggle", key="aim_prediction", label="Prediction"},
        {type="slider", key="aim_smooth",     label="Smooth alpha", min=0.05, max=1.0, step=0.01, fmt="%.2f"},
        {type="slider", key="aim_fov",        label="Aimbot FOV",   min=30,   max=400, step=5,    fmt="%d°"},
        {type="slider", key="aim_prediction_scale", label="Prediction scale", min=0, max=3, step=0.05, fmt="%.2f"},
        {type="toggle", key="silent_enabled", label="Silent aim"},
        {type="cycle",  key="silent_bone",    label="Silent bone",  options={"Head","UpperTorso","HumanoidRootPart"}},
        {type="toggle", key="trigger_enabled",label="Triggerbot"},
        {type="slider", key="trigger_delay_ms", label="Trigger delay", min=0,  max=500,  step=5,  fmt="%dms"},
        {type="slider", key="trigger_range",  label="Trigger range",  min=50, max=2000, step=50, fmt="%dm"},
        {type="slider", key="trigger_fov", label="Trigger FOV", min=5, max=180, step=5, fmt="%d°"},
        {type="toggle", key="target_lock_enabled", label="Target lock"},
        {type="slider", key="target_lock_grace_ms", label="Lock grace", min=0, max=1000, step=10, fmt="%dms"},
        {type="slider", key="target_switch_margin", label="Switch margin", min=0, max=1, step=0.05, fmt="%.2f"},
        {type="slider", key="aim_max_distance", label="Max aim distance", min=50, max=3000, step=50, fmt="%dm"},
        {type="cycle", key="prediction_mode", label="Prediction mode", options={"off","fixed","adaptive"}},
        {type="slider", key="projectile_speed", label="Projectile speed", min=1, max=3000, step=25, fmt="%d"},
        {type="slider", key="latency_ms", label="Latency", min=0, max=300, step=5, fmt="%dms"},
        {type="slider", key="max_prediction", label="Max prediction", min=0, max=1, step=0.05, fmt="%.2f"},
        {type="toggle", key="humanized_smoothing", label="Rate limit smoothing"},
        {type="slider", key="max_turn_rate", label="Max turn rate", min=1, max=30, step=1, fmt="%d°/f"},
    },
}

-- ============================================================
-- TARGET SELECTION
-- ============================================================
local state = {
    phase = "idle",
    target = nil,
    target_score = math.huge,
    acquired_at = 0,
    last_seen = 0,
    last_switch = 0,
    hook_status = {},
}

local function number(value, fallback, min, max)
    value = tonumber(value) or fallback
    if min then value = math.max(min, value) end
    if max then value = math.min(max, value) end
    return value
end

local function get_part(player, bone)
    if not player or not player.Character then return nil end
    return VW.util.get_part(player.Character, bone)
end

local function target_is_valid(player, bone, max_dist, require_visible)
    if not player or not VW.util.is_alive(player, true) then return false end
    local part = get_part(player, bone)
    local camera = VW.util.camera()
    if not part or not camera then return false end
    local distance = (part.Position - camera.CFrame.Position).Magnitude
    if distance > number(max_dist, 1200, 1, 10000) then return false end
    if require_visible and not VW.util.ray_visible(nil, part.Position, player.Character) then return false end
    return true
end

local function target_velocity(part)
    if not part then return Vector3.new() end
    local velocity = part.AssemblyLinearVelocity or part.Velocity
    return typeof(velocity) == "Vector3" and velocity or Vector3.new()
end

local function prediction_time(distance)
    local cfg = VW.config.aim
    local mode = cfg.prediction_mode or "adaptive"
    if mode == "off" then return 0 end
    if mode == "fixed" then
        return number(cfg.max_prediction, 0.1, 0, 2)
    end
    local speed = number(cfg.projectile_speed, 300, 1, 10000)
    local latency = number(cfg.latency_ms, 0, 0, 1000) / 1000
    return math.min(number(cfg.max_prediction, 0.35, 0, 2), distance / speed + latency)
end

local function target_position(player, bone)
    local char = player.Character
    if not char then return nil end
    local camera = VW.util.camera()
    if not camera then return nil end
    local part = char:FindFirstChild(bone) or char:FindFirstChild("HumanoidRootPart")
    if not part then return nil end
    local pos = part.Position
    if VW.get("aim", "aim_prediction") and (VW.get("aim", "prediction_mode") or "adaptive") ~= "off" then
        local d = (pos - camera.CFrame.Position).Magnitude
        local lead = prediction_time(d) * number(VW.get("aim", "aim_prediction_scale"), 1, 0, 5)
        pos = pos + target_velocity(part) * lead
    end
    return pos
end

local function pick_target(bone, fov_deg, max_dist)
    local camera = VW.util.camera()
    if not camera then return nil end
    local center = VW.util.screen_center()
    local fov_px = VW.util.fov_pixels(fov_deg)
    local best, best_score = nil, math.huge
    local vis_only = VW.get("aim", "aim_visible_only")
    local cfg = VW.config.aim
    max_dist = number(max_dist, cfg.aim_max_distance or 1200, 1, 10000)

    if cfg.target_lock_enabled and target_is_valid(state.target, bone, max_dist, vis_only) then
        local locked_part = get_part(state.target, bone)
        local locked_screen, locked_on = VW.util.world_to_screen(locked_part.Position)
        if locked_on then
            local locked_delta = (locked_screen - center).Magnitude
            if locked_delta <= fov_px then
                state.phase = "locked"
                state.last_seen = os.clock()
                return state.target
            end
        end
    elseif state.target and os.clock() - state.last_seen < number(cfg.target_lock_grace_ms, 180, 0, 5000) / 1000 then
        state.phase = "reacquiring"
    else
        state.target = nil
    end

    local screen_weight = number(cfg.target_screen_weight, 0.7, 0, 1)
    local distance_weight = number(cfg.target_distance_weight, 0.3, 0, 1)
    local weight_total = math.max(screen_weight + distance_weight, 0.001)
    screen_weight, distance_weight = screen_weight / weight_total, distance_weight / weight_total

    for _, player in ipairs(Players:GetPlayers()) do
        if VW.util.is_alive(player, true) then
            local part = VW.util.get_part(player.Character, bone)
            if part then
                local sp, on = VW.util.world_to_screen(part.Position)
                if on then
                    local d = (sp - center).Magnitude
                    if d <= fov_px then
                        local wd = (part.Position - camera.CFrame.Position).Magnitude
                        if wd <= max_dist then
                            if (not vis_only) or VW.util.ray_visible(nil, part.Position, player.Character) then
                                local screen_score = math.clamp(d / math.max(fov_px, 1), 0, 1)
                                local distance_score = math.clamp(wd / max_dist, 0, 1)
                                local score = screen_score * screen_weight + distance_score * distance_weight
                                if player == state.target then score = score * 0.75 end
                                if score < best_score then
                                    best = player
                                    best_score = score
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    if best then
        local margin = number(cfg.target_switch_margin, 0.12, 0, 1)
        if state.target and state.target ~= best and state.target_score < math.huge and best_score > state.target_score * (1 - margin) then
            best = state.target
        end
        if state.target ~= best then state.last_switch = os.clock() end
        state.target, state.target_score = best, best_score
        state.acquired_at = state.acquired_at > 0 and state.acquired_at or os.clock()
        state.last_seen = os.clock()
        state.phase = "locked"
    else
        state.phase = state.target and "reacquiring" or "idle"
    end
    return best
end

-- Public exports used by other modules. Keep these wrappers stable so the
-- implementation can change without breaking the hit-claim integration.
function M.target_position(player, bone)
    return target_position(player, bone)
end

function M.pick_target(bone, fov_deg, max_dist)
    return pick_target(bone, fov_deg, max_dist)
end

-- ============================================================
-- AIMBOT (camera move)
-- ============================================================
local function do_aim()
    local cfg = VW.config.aim
    if cfg.aim_mode == "silent" then return end

    local target = pick_target(cfg.aim_bone, cfg.aim_fov, cfg.aim_max_distance)
    if not target then return end
    local pos = target_position(target, cfg.aim_bone)
    if not pos then return end

    local cam = VW.util.camera()
    if not cam then return end
    local offset = pos - cam.CFrame.Position
    if offset.Magnitude < 0.001 then return end
    if cfg.aim_mode == "rage" then
        cam.CFrame = CFrame.lookAt(cam.CFrame.Position, pos)
    else -- smooth
        local current = cam.CFrame.LookVector
        local desired = offset.Unit
        local alpha = number(cfg.aim_smooth, 0.22, 0.001, 1)
        if cfg.humanized_smoothing then
            alpha = math.min(alpha, number(cfg.max_turn_rate, 12, 0.1, 180) * 0.0167)
        end
        local new_dir = current:Lerp(desired, alpha)
        if new_dir.Magnitude < 0.001 then return end
        new_dir = new_dir.Unit
        local new_cf = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + new_dir)
        cam.CFrame = cam.CFrame:Lerp(new_cf, alpha)
    end
end

-- ============================================================
-- SILENT AIM (remote hook)
-- ============================================================
local orig_methods = {}   -- [remote] = original FireServer/InvokeServer
local hooked = false

-- Optional per-remote argument maps. Empty by default to preserve the
-- original compatibility mode; games can add exact schemas when known.
M.remote_adapters = {}

local function is_silent_active()
    return VW.get("aim", "silent_enabled") and UserInputService:IsKeyDown(VW.key("silent_hold") or Enum.KeyCode.Q)
end

local function rewrite_args(args, pos, remote)
    local out = {}
    local rules = remote and M.remote_adapters[remote.Name]
    if rules then
        for i, value in ipairs(args) do out[i] = value end
        for _, index in ipairs(rules.position_indices or {}) do out[index] = pos end
        for _, index in ipairs(rules.cframe_indices or {}) do
            local original = args[index]
            if typeof(original) == "CFrame" then out[index] = CFrame.lookAt(original.Position, pos) end
        end
        return out
    end
    for i = 1, #args do
        local a = args[i]
        local t = typeof(a)
        if t == "Vector3" then
            out[i] = pos
        elseif t == "CFrame" then
            out[i] = CFrame.lookAt(a.Position, pos)
        else
            out[i] = a
        end
    end
    return out
end

local function make_wrapper(remote, orig)
    return function(self, ...)
        local args = {...}
        if is_silent_active() then
            local target = pick_target(VW.get("aim", "silent_bone"), VW.get("aim", "aim_fov"), VW.get("aim", "aim_max_distance"))
            if target then
                local pos = target_position(target, VW.get("aim", "silent_bone"))
                if pos then
                    args = rewrite_args(args, pos, remote)
                end
            end
        end
        return orig(self, table.unpack(args))
    end
end

local function install_hooks()
    if hooked then return end
    hooked = true
    if not VW.capabilities or not VW.capabilities.hookfunction then
        state.hook_status["*"] = "unsupported"
        return
    end
    local failed = 0
    for _, name in ipairs(VW.config.aim.silent_remotes) do
        local r = VW.remotes[name]
        if r and (r:IsA("RemoteEvent") or r:IsA("RemoteFunction")) then
            local method = r:IsA("RemoteEvent") and "FireServer" or "InvokeServer"
            local orig = r[method]
            orig_methods[r] = {method = method, orig = orig}
            local ok = VW.safe_hook(orig, make_wrapper(r, orig))
            state.hook_status[name] = ok and "installed" or "failed"
            if not ok then
                failed = failed + 1
            end
        end
    end
    if failed > 0 then
        VW.log("silent", failed .. " hook(s) unavailable; silent mode remains disabled for those remotes")
    end
end

local function remove_hooks()
    for r, info in pairs(orig_methods) do
        VW.safe_hook(r[info.method], info.orig)
    end
    orig_methods = {}
    hooked = false
end

-- ============================================================
-- TRIGGERBOT
-- ============================================================
local last_trigger = 0
local TOOL_MAP = {
    AssaultRifle="FireRifle", K433="FireRifle", GX36="FireRifle", SK556="FireRifle",
    BT762="FireRifle", MX65="FireRifle", RN545="FireRifle", KA4="FireRifle",
    Pistol="FirePistol", SV20="FirePistol", ZK10="FirePistol", DR27="FirePistol",
    Sniper="FireSniper", RX10="FireSniper", SC11="FireSniper", VX50="FireSniper",
    SMG="FireSMG", CQ10="FireSMG", KP50="FireSMG", HM45="FireSMG", TK17="FireSMG",
    SP44="FireSMG", PD46="FireSMG",
    LMG="FireLMG", MG60="FireLMG", BX110="FireLMG", HX83="FireLMG", KT8="FireLMG",
    NX68="FireLMG", GR240="FireLMG",
    DMR="FireDMR", FS16="FireDMR", GV12="FireDMR", QS9="FireDMR", KR54="FireDMR", HR20="FireDMR",
    Shotgun="FireShotgun", TX14="FireShotgun", RK18="FireShotgun", SO2="FireShotgun",
    HandCannon="FireHandCannon",
}

local function tool_remote()
    local tool = VW.util.equipped_tool(LP)
    if not tool then return "FireRifle" end
    for k, v in pairs(TOOL_MAP) do
        if string.find(tool.Name, k, 1, true) then return v end
    end
    return "FireRifle"
end

local function do_trigger()
    local cfg = VW.config.aim
    if not cfg.trigger_enabled then return end
    local key = VW.key("trigger_hold") or Enum.KeyCode.R
    if not UserInputService:IsKeyDown(key) then return end

    local now = os.clock() * 1000
    if now - last_trigger < cfg.trigger_delay_ms then return end

    local target = pick_target(cfg.aim_bone, cfg.trigger_fov or cfg.aim_fov, cfg.trigger_range)
    if not target then return end
    local part = VW.util.get_part(target.Character, cfg.aim_bone)
    if not part then return end
    if cfg.aim_visible_only and not VW.util.ray_visible(nil, part.Position, target.Character) then return end

    last_trigger = now
    local r = VW.remotes[tool_remote()]
    if r and r:IsA("RemoteEvent") then
        pcall(function() r:FireServer(part.Position) end)
    end
end

-- ============================================================
-- RENDER
-- ============================================================
local aim_key = Enum.KeyCode.E
local silence_key = Enum.KeyCode.Q
local trigger_key = Enum.KeyCode.R

function M.render()
    if not VW.util.camera() then return end

    local aim_hold = UserInputService:IsKeyDown(VW.key("aim_hold") or aim_key)
    if aim_hold and VW.get("aim", "aim_enabled") then
        do_aim()
    end
    do_trigger()
end

function M.init()
    state.phase = "idle"
    state.target = nil
    install_hooks()
end

function M.unload()
    state.phase = "unloading"
    state.target = nil
    remove_hooks()
end

function M.get_state()
    return state
end

function M.clear_target()
    state.target = nil
    state.target_score = math.huge
    state.phase = "idle"
end

-- ============================================================
-- aKEYBINDS
-- ============================================================
VW.bind_key("aim_hold",     aim_key)
VW.bind_key("silent_hold",  silence_key)
VW.bind_key("trigger_hold", trigger_key)

VW.on("key", function(name, input)
    if name == "aim_mode_cycle" then
        local opts = {"smooth", "rage", "silent"}
        local cur = VW.get("aim", "aim_mode")
        local idx = 1
        for i, v in ipairs(opts) do if v == cur then idx = i; break end end
        VW.set("aim", "aim_mode", opts[(idx % #opts) + 1])
    end
end)

VW.on("config_changed", function(module, key)
    if module ~= "aim" then return end
    if key == "aim_bone" or key == "aim_visible_only" or key == "aim_max_distance" then
        M.clear_target()
    end
end)

VW.bind_key("aim_mode_cycle", Enum.KeyCode.F3)

VW.register_module("aim", M)
return M
