-- send.lua: type a prompt into a Claude's pane and press Enter, exactly as
-- if it were typed in that tab. Used by rexboard.
--   rex do send.lua --args '{"session_id": "...", "block_id": "...", "text": "..."}'

local a = rex.args
if not (a.session_id and a.block_id and a.text) then
  error("need session_id, block_id and text", 0)
end

local function write(data)
  local _, err = rex.call("block.method", {
    session_id = a.session_id, block_id = a.block_id,
    method = "write", args = { data = data },
  })
  if err ~= nil then error(err, 0) end
end

rex.call("session.attach", { session_id = a.session_id })
-- Newlines would submit early or split the prompt; the board sends one line.
write((a.text:gsub("[\r\n]+", " ")))
-- Give the TUI a beat to take the text before Enter, or it can be swallowed.
rex.sleep(0.25)
write("\r")
