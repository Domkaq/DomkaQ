-- VW aim module v3.2.0 — aimbot, silent aim, triggerbot.
local VW = _G.VW
if not VW then error("VW: load core.lua first") end

local Players          = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local LP               = Players.LocalPlayer
local M = {}

M.config = {
    aim_enabled       = true,
    aim_mode          = "smooth",
    aim_bone          = "Head",
    aim_smooth        = 0.35,
    aim_fov           = 140,
    aim_visible_only  = false,
    aim_prediction    = false,
    aim_prediction_scale = 1.0,

    silent_enabled    = true,
    silent_bone       = "Head",
    silent_fov        = 140,
    silent_remotes    = {
        "FireRifle","FirePistol","FireSniper","FireSMG","FireLMG","FireDMR",
        "FireShotgun","FireHandCannon","FireAA","FireFlame","FireRocket",
        "GroundFire","FieldGunFire","EmplacementFire","TankFire","TankShot",
        "HeliFire","HeliDoorFire","MeleeSwing","KnifeHit","Punch","ShovelDig"
    },

    trigger_enabled       = true,
    trigger_auto          = true,
    trigger_delay_ms      = 30,
    trigger_range         = 500,
    trigger_fov           = 60,
    trigger_fire_hitclaim = true,

    target_lock_enabled   = true,
    target_lock_grace_ms  = 180,
    target_switch_margin  = 0.12,
    target_screen_weight  = 0.70,
    target_distance_weight = 0.30,
    aim_max_distance      = 1500,

    prediction_mode       = "off",
    projectile_speed      = 300,
    latency_ms            = 0,
    max_prediction        = 0.35,

    humanized_smoothing   = false,
    max_turn_rate         = 12,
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
        {type="slider", key="silent_fov",     label="Silent FOV",   min=30,   max=400, step=5,    fmt="%d°"},
        {type="toggle", key="trigger_enabled",label="Triggerbot"},
        {type="toggle", key="trigger_auto",   label="Trigger auto (no key)"},
        {type="toggle", key="trigger_fire_hitclaim", label="Trigger fires HitClaim"},
        {type="slider", key="trigger_delay_ms", label="Trigger delay", min=0,  max=500,  step=5,  fmt="%dms"},
        {type="slider", key="trigger_range",  label="Trigger range",  min=50, max=2000, step=50, fmt="%dm"},
        {type="slider", key="trigger_fov",    label="Trigger FOV",    min=5,  max=180,  step=5,  fmt="%d°"},
        {type="toggle", key="target_lock_enabled", label="Target lock"},
        {type="slider", key="target_lock_grace_ms", label="Lock grace", min=0, max=1000, step=10, fmt="%dms"},
        {type="slider", key="target_switch_margin", label="Switch margin", min=0, max=1, step=0.05, fmt="%.2f"},
        {type="slider", key="aim_max_distance", label="Max aim distance", min=50, max=3000, step=50, fmt="%dm"},
        {type="cycle",  key="prediction_mode", label="Prediction mode", options={"off","fixed","adaptive"}},
        {type="slider", key="projectile_speed", label="Projectile speed", min=1, max=3000, step=25, fmt="%d"},
        {type="slider", key="latency_ms", label="Latency", min=0, max=300, step=5, fmt="%dms"},
        {type="slider", key="max_prediction", label="Max prediction", min=0, max=1, step=0.05, fmt="%.2f"},
        {type="toggle", key="humanized_smoothing", label="Rate limit smoothing"},
        {type="slider", key="max_turn_rate", label="Max turn rate", min=1, max=30, step=1, fmt="%d°/f"},
    },
}

local state = {
    phase = "idle",
    target = nil,
    target_score = math.huge,
    last_seen = 0,
    hook_status = {},
}

local function number(v, fb, mn, mx)
    v = tonumber(v) or fb
    if mn then v = math.max(mn, v) end
    if mx then v = math.min(mx, v) end
    return v
end

local function get_part(player, bone)
    if not player or not player.Character then return nil end
    return VW.util.get_part(player.Character, bone)
end

local function target_is_valid(player, bone, max_dist, vis)
    if not player or not VW.util.is_alive(player, true) then return false end
    local part = get_part(player, bone)
    local cam = VW.util.camera()
    if not part or not cam then return false end
    local d = (part.Position - cam.CFrame.Position).Magnitude
    if d > number(max_dist, 1500, 1, 10000) then return false end
    if vis and not VW.util.ray_visible(nil, part.Position, player.Character) then return false end
    return true
end

local function target_position(player, bone)
    local char = player.Character
    if not char then return nil end
    local cam = VW.util.camera()
    if not cam then return nil end
    local part = char:FindFirstChild(bone) or char:FindFirstChild("HumanoidRootPart")
    if not part then return nil end
    return part.Position
end

local function pick_target(bone, fov_deg, max_dist)
    local cam = VW.util.camera()
    if not cam then return nil end
    local center = VW.util.screen_center()
    local fov_px = VW.util.fov_pixels(fov_deg)
    local best, best_score = nil, math.huge
    local vis = VW.get("aim", "aim_visible_only")
    local cfg = VW.config.aim
    max_dist = number(max_dist, cfg.aim_max_distance or 1500, 1, 10000)

    if cfg.target_lock_enabled and target_is_valid(state.target, bone, max_dist, vis) then
        local locked_part = get_part(state.target, bone)
        local locked_screen, locked_on = VW.util.world_to_screen(locked_part.Position)
        if locked_on then
            if (locked_screen - center).Magnitude <= fov_px then
                state.phase = "locked"; state.last_seen = os.clock()
                return state.target
            end
        end
    elseif state.target and os.clock() - state.last_seen < number(cfg.target_lock_grace_ms, 180, 0, 5000) / 1000 then
        state.phase = "reacquiring"
    else
        state.target = nil
    end

    local sw = number(cfg.target_screen_weight, 0.7, 0, 1)
    local dw = number(cfg.target_distance_weight, 0.3, 0, 1)
    local tw = math.max(sw + dw, 0.001)
    sw, dw = sw / tw, dw / tw

    for _, player in ipairs(Players:GetPlayers()) do
        if VW.util.is_alive(player, true) then
            local part = VW.util.get_part(player.Character, bone)
            if part then
                local sp, on = VW.util.world_to_screen(part.Position)
                if on then
                    local d = (sp - center).Magnitude
                    if d <= fov_px then
                        local wd = (part.Position - cam.CFrame.Position).Magnitude
                        if wd <= max_dist then
                            if (not vis) or VW.util.ray_visible(nil, part.Position, player.Character) then
                                local sscore = math.clamp(d / math.max(fov_px, 1), 0, 1)
                                local dscore = math.clamp(wd / max_dist, 0, 1)
                                local score = sscore * sw + dscore * dw
                                if player == state.target then score = score * 0.75 end
                                if score < best_score then best = player; best_score = score end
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
        state.target, state.target_score = best, best_score
        state.last_seen = os.clock()
        state.phase = "locked"
    else
        state.phase = state.target and "reacquiring" or "idle"
    end
    return best
end

function M.target_position(p, b) return target_position(p, b) end
function M.pick_target(b, f, d) return pick_target(b, f, d) end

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
    else
        local current = cam.CFrame.LookVector
        local desired = offset.Unit
        local alpha = number(cfg.aim_smooth, 0.35, 0.001, 1)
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
-- SILENT AIM
-- ============================================================
local orig_methods = {}
local hooked = false
M.remote_adapters = {}

local function is_silent_active()
    return VW.get("aim", "silent_enabled") and VW.key_down("silent_hold")
end

local function rewrite_args(args, pos, remote)
    local out = {}
    local rules = remote and M.remote_adapters[remote.Name]
    if rules then
        for i, v in ipairs(args) do out[i] = v end
        for _, idx in ipairs(rules.position_indices or {}) do out[idx] = pos end
        for _, idx in ipairs(rules.cframe_indices or {}) do
            local o = args[idx]
            if typeof(o) == "CFrame" then out[idx] = CFrame.lookAt(o.Position, pos) end
        end
        return out
    end

    for i = 1, #args do out[i] = args[i] end
    local vectors = {}
    for i = 1, #args do
        if typeof(args[i]) == "Vector3" then table.insert(vectors, i) end
    end
    if #vectors == 0 then
        return out
    elseif #vectors == 1 then
        out[vectors[1]] = pos
    else
        local origin = args[vectors[1]]
        local dir = pos - origin
        if dir.Magnitude < 0.001 then dir = Vector3.new(0, 0, -1) end
        out[vectors[2]] = dir.Unit
    end
    for i = 1, #args do
        if typeof(args[i]) == "CFrame" then
            out[i] = CFrame.lookAt(args[i].Position, pos)
        end
    end
    return out
end

local function make_wrapper(remote, orig)
    return function(self, ...)
        local args = {...}
        if is_silent_active() then
            local target = pick_target(
                VW.get("aim", "silent_bone"),
                VW.get("aim", "silent_fov") or VW.get("aim", "aim_fov"),
                VW.get("aim", "aim_max_distance")
            )
            if target then
                local pos = target_position(target, VW.get("aim", "silent_bone"))
                if pos then args = rewrite_args(args, pos, remote) end
            end
        end
        return orig(self, table.unpack(args))
    end
end

local function install_hooks()
    if hooked then return end
    if not VW.capabilities or not VW.capabilities.hookfunction then
        state.hook_status["*"] = "unsupported"
        return
    end
    hooked = true
    local failed = 0
    for _, name in ipairs(VW.config.aim.silent_remotes) do
        local r = VW.remotes[name]
        if r and (r:IsA("RemoteEvent") or r:IsA("RemoteFunction") or r:IsA("UnreliableRemoteEvent")) then
            local method = r:IsA("RemoteFunction") and "InvokeServer" or "FireServer"
            local orig = r[method]
            orig_methods[r] = {method = method, orig = orig}
            local ok = VW.safe_hook(orig, make_wrapper(r, orig))
            state.hook_status[name] = ok and "installed" or "failed"
            if not ok then failed = failed + 1 end
        end
    end
    if failed > 0 then VW.log("aim", failed .. " silent hooks failed") end
end

local function remove_hooks()
    for r, info in pairs(orig_methods) do VW.safe_hook(r[info.method], info.orig) end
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

local function trigger_fire_once(target, part)
    local cam = VW.util.camera()
    local origin = cam.CFrame.Position
    local dir = (part.Position - origin).Unit
    local remote_name = tool_remote()
    local r = VW.remotes[remote_name]
    local fired = false

    if r and (r:IsA("RemoteEvent") or r:IsA("UnreliableRemoteEvent")) then
        -- try multiple arg shapes
        pcall(function() r:FireServer(part.Position) end)
        pcall(function() r:FireServer(origin, dir) end)
        pcall(function() r:FireServer(origin, part.Position) end)
        pcall(function() r:FireServer(part) end)
        fired = true
    end

    if VW.get("aim", "trigger_fire_hitclaim") then
        local hc = VW.remotes["HitClaim"]
        if hc and (hc:IsA("RemoteEvent") or hc:IsA("UnreliableRemoteEvent")) then
            pcall(function() hc:FireServer(target, part, part.Position) end)
        end
    end
    return fired
end

local function do_trigger()
    local cfg = VW.config.aim
    if not cfg.trigger_enabled then return end
    local hold = VW.key_down("trigger_hold")
    if not hold and not cfg.trigger_auto then return end
    local now = os.clock() * 1000
    if now - last_trigger < cfg.trigger_delay_ms then return end
    local target = pick_target(cfg.aim_bone, cfg.trigger_fov or cfg.aim_fov, cfg.trigger_range)
    if not target then return end
    local part = VW.util.get_part(target.Character, cfg.aim_bone)
    if not part then return end
    if cfg.aim_visible_only and not VW.util.ray_visible(nil, part.Position, target.Character) then return end
    last_trigger = now
    trigger_fire_once(target, part)
end

function M.render()
    if not VW.util.camera() then return end
    if VW.key_down("aim_hold") and VW.get("aim", "aim_enabled") then do_aim() end
    do_trigger()
end

function M.init()
    state.phase = "idle"; state.target = nil
    install_hooks()
end

function M.retry_hooks() remove_hooks(); install_hooks(); return state.hook_status end
function M.unload() state.phase = "unloading"; state.target = nil; remove_hooks() end
function M.get_state() return state end
function M.clear_target() state.target = nil; state.target_score = math.huge; state.phase = "idle" end

VW.bind_key("aim_hold",     Enum.KeyCode.E)
VW.bind_key("silent_hold",  Enum.KeyCode.Q)
VW.bind_key("trigger_hold", Enum.KeyCode.R)

VW.on("key", function(name)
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

VW.on("remotes_rescanned", function() M.retry_hooks() end)

VW.bind_key("aim_mode_cycle", Enum.KeyCode.F3)

VW.register_module("aim", M)
return M
