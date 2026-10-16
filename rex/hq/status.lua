-- status.lua: one snapshot of every pane in every Rex session, for rexboard
-- and the HQ Claude. Everything happens in this one `rex do` (one process).
--   rex do ~/.config/rex/hq/status.lua --json

local TERMINAL = "com.superlogical.terminal"

-- Most urgent record wins when a pane reports several.
local RANK = { blocked = 1, error = 2, done = 3, working = 4, idle = 5 }

local function block_method(session_id, block_id, method)
  return rex.call("block.method", {
    session_id = session_id, block_id = block_id, method = method,
  })
end

local function pick(records)
  local best
  for _, r in ipairs(records or {}) do
    if not best or (RANK[r.state] or 9) < (RANK[best.state] or 9) then best = r end
  end
  return best
end

local rows = {}
for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do
  -- Calls on a session only work once attached to it; attach returns its
  -- view, which gives tab numbers matching cmd+1..9.
  local tab = {}
  local att = rex.call("session.attach", { session_id = s.session_id }) or {}
  local view = att.view or att
  for i, w in ipairs(view.windows or {}) do tab[w.window_id] = i end

  local blocks = rex.call("session.list_blocks", { session_id = s.session_id })
  for _, b in ipairs((blocks or {}).blocks or {}) do
    if b.creator_name == TERMINAL and b.placement == "placed" then
      local status = block_method(s.session_id, b.block_id, "program_status")
      local proc   = block_method(s.session_id, b.block_id, "process")
      local rec    = pick((status or {}).records) or {}
      local fg     = (proc or {}).foreground or {}
      rows[#rows + 1] = {
        session_id = s.session_id,
        session    = s.label,
        window_id  = b.window_id,
        tab        = tab[b.window_id],
        block_id   = b.block_id,
        state      = rec.state,
        kind       = rec.kind,
        msg        = rec.msg,
        app        = rec.effective_app or rec.app,
        updated_at = rec.updated_at,
        fg_name    = fg.name,
        fg_pid     = fg.pid,
        cwd        = fg.cwd,
      }
    end
  end
end
return rows
