-- Is sofa mode on? Written by couch (~/.local/bin/couch) before it reloads Hyprland,
-- so monitors.lua and sofa.lua apply the right layout and rules on every reload.
local f = io.open(os.getenv("HOME") .. "/.local/share/couch/state.json", "r")
if not f then return false end
local state = f:read("*a")
f:close()

-- sofa state from before a reboot would bring up the tv layout on a dark tv
local boot = state:match('"boot"%s*:%s*"([^"]*)"')
local b = io.open("/proc/sys/kernel/random/boot_id", "r")
if boot and b then
    local now = b:read("*l")
    b:close()
    if boot ~= now then return false end
end
return state:find('"mode"%s*:%s*"sofa"') ~= nil
