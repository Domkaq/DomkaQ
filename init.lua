-- VW Overlay entrypoint.
-- All modules are stored in the repository root.
-- The public loader should execute this file, not the individual modules.

local BASE = "https://raw.githubusercontent.com/Domkaq/DomkaQ/main/"
local FILES = {
    "core.lua",
    "visuals.lua",
    "aim.lua",
    "exploits.lua",
    "movement.lua",
    "gui.lua",
}

local MAX_ATTEMPTS = 3
local RETRY_DELAY = 0.35
local loaded = {}

local function fail(message)
    error("VW: " .. tostring(message), 2)
end

local function wait_retry(seconds)
    if task and task.wait then
        task.wait(seconds)
    elseif wait then
        wait(seconds)
    end
end

local function normalize_base(base)
    base = tostring(base or "")
    if base == "" then fail("GitHub BASE is empty") end
    if string.find(base, "<user>", 1, true) or string.find(base, "<repo>", 1, true) then
        fail("replace <user>/<repo> in BASE with your real GitHub path")
    end
    if not (string.match(base, "^https://raw%.githubusercontent%.com/")
        or string.match(base, "^https://cdn%.jsdelivr%.net/gh/")) then
        fail("BASE must be a raw.githubusercontent.com or cdn.jsdelivr.net/gh/ URL")
    end
    return string.gsub(base, "/+$", "") .. "/"
end

local function unload_previous()
    local previous = rawget(_G, "VW")
    if previous and type(previous.unload) == "function" then
        local ok, err = pcall(previous.unload)
        if not ok then warn("VW: previous instance cleanup failed: " .. tostring(err)) end
    end
    _G.VW = nil
end

local function fetch_source(url, name)
    local last_error = "unknown HTTP error"
    for attempt = 1, MAX_ATTEMPTS do
        local ok, result = pcall(game.HttpGet, game, url)
        if ok and type(result) == "string" and #result > 0 then
            if string.find(result, "404: Not Found", 1, true) then
                fail("404 for " .. url)
            end
            return result
        end
        last_error = tostring(result)
        if attempt < MAX_ATTEMPTS then wait_retry(RETRY_DELAY * attempt) end
    end
    fail("failed to download " .. name .. " after " .. MAX_ATTEMPTS .. " attempts: " .. last_error)
end

local function compile_and_run(source, name)
    if type(loadstring) ~= "function" then fail("loadstring is unavailable") end
    local chunk, compile_error = loadstring(source, "VW/" .. name)
    if not chunk then fail("failed to compile " .. name .. ": " .. tostring(compile_error)) end
    local ok, result = pcall(chunk)
    if not ok then fail("failed to execute " .. name .. ": " .. tostring(result)) end
    return result
end

local function load_module(base, name)
    if loaded[name] then return loaded[name] end
    local result = compile_and_run(fetch_source(base .. name, name), name)
    loaded[name] = result or true
    return result
end

local base = normalize_base(rawget(_G, "VW_BASE_URL") or BASE)
unload_previous()

load_module(base, FILES[1])
if not rawget(_G, "VW") then fail("core.lua did not initialize _G.VW") end

local module_errors = {}
for index = 2, #FILES do
    local name = FILES[index]
    local ok, err = pcall(load_module, base, name)
    if not ok then
        module_errors[name] = tostring(err)
        warn("VW: " .. name .. " skipped: " .. tostring(err))
    end
end

local VW = rawget(_G, "VW")
if type(VW.boot) ~= "function" then fail("core.lua has no boot function") end
local boot_ok, boot_error = pcall(VW.boot)
if not boot_ok then fail("boot failed: " .. tostring(boot_error)) end

VW.loader = {
    base = base,
    files = FILES,
    loaded = loaded,
    errors = module_errors,
    version = "2.2.0",
}

return VW
