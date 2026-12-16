local VW = _G.VW
local M = {}
M.config = { my_toggle = true, my_value = 50 }
M.schema = {
    section = "MyFeature",
    widgets = {
        {type="toggle", key="my_toggle", label="My toggle"},
        {type="slider", key="my_value", label="My value", min=0, max=100, step=5, fmt="%d"},
    },
}
function M.tick(dt)  -- optional
    if VW.get("myfeature", "my_toggle") then
        -- do stuff
    end
end
VW.register_module("myfeature", M)
return M
