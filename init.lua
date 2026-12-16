-- VW Overlay entrypoint.
-- Usage: _G.VW = loadstring(game:HttpGet("https://raw.githubusercontent.com/<user>/<repo>/main/vw-overlay/init.lua"))()

local BASE = "https://raw.githubusercontent.com/<user>/<repo>/main/vw-overlay/"
local FILES = {"core.lua", "visuals.lua", "aim.lua", "exploits.lua", "movement.lua", "myfeature.lua", "gui.lua"}

if _G.VW and _G.VW.unload then
    pcall(_G.VW.unload)
end

local function fetch(name)
    local ok_http, src = pcall(game.HttpGet, game, BASE .. name)
    if not ok_http or type(src) ~= "string" or src == "" then
        error("VW: failed to download " .. name .. ": " .. tostring(src))
    end
    local fn, err = loadstring(src, name)
    if not fn then error("VW: failed to load " .. name .. ": " .. tostring(err)) end
    return fn()
end

for _, f in ipairs(FILES) do
    local ok, res = pcall(fetch, f)
    if not ok then
        warn("VW: " .. f .. " error: " .. tostring(res))
    end
end

if not _G.VW then error("VW: core.lua did not initialize _G.VW") end
if type(_G.VW.boot) == "function" then
    local ok, err = pcall(_G.VW.boot)
    if not ok then error("VW: boot failed: " .. tostring(err)) end
end
