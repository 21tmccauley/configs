-- autosave.lua: save a Rex layout snapshot every 30s (see snapshot.lua).
-- Run by the LaunchAgent com.tatemccauley.rex-autosave:
--   rex --autostart=false do ~/.config/rex/autosave.lua
-- When the server goes away the save fails, the script exits, and launchd
-- starts it again, so it reconnects to the next server by itself.
local M = dofile(os.getenv("HOME") .. "/.config/rex/snapshot.lua")
local INTERVAL = tonumber(rex.args and rex.args.interval) or 30

while true do
  local ok, res = pcall(M.save)
  if not ok then
    io.stderr:write(os.date("%H:%M:%S "), "save failed, exiting: ", tostring(res), "\n")
    rex.stop(1)
  elseif res ~= "unchanged" then
    io.stderr:write(os.date("%H:%M:%S "), res, "\n")
  end
  rex.sleep(INTERVAL)
end
