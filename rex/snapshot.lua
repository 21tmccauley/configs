-- snapshot.lua: save every Rex session's layout, and bring it back after a
-- server restart. Loaded by init.lua (Restore Sessions action) and by
-- autosave.lua (the LaunchAgent loop that saves every 30s).
--
-- A snapshot records, per session: its tabs, each tab's split tree, and per
-- pane its cwd, label, and what was running. Claude panes keep their chat ID
-- (from ~/.claude/sessions/<pid>.json), so restore runs `claude --resume`.
-- Each server instance gets its own file, so the empty sessions a fresh
-- server starts with never overwrite what the old server had.
--
--   rex do ~/.config/rex/init.lua --action save_sessions
--   rex do ~/.config/rex/init.lua --action restore_sessions [dry_run=true]
--
-- Files: ~/.local/state/rex-snapshots/{index.lua,<instance>.lua}

local M = {}

local HOME     = os.getenv("HOME")
local DIR      = HOME .. "/.local/state/rex-snapshots"
local INDEX    = DIR .. "/index.lua"
local KEEP     = 30
local TERMINAL = "com.superlogical.terminal"
local SHELL    = "com.superlogical.terminal.shell"
local HQ       = HOME .. "/.config/rex/hq"

-- Programs that are safe to start again in their pane's cwd. Only argv0 is
-- visible, so arguments are lost (yazi opens the cwd, hx opens its picker).
local RERUN = {
  lazygit = true, yazi = true, btop = true, htop = true, hx = true,
  nvim = true, vim = true, k9s = true, lazydocker = true, tig = true,
}
local SHELLS = { zsh = true, ["-zsh"] = true, bash = true, fish = true, sh = true, login = true }

-- ── serialization (snapshots are Lua tables, read back with dofile) ─────

local function ser(v, ind)
  ind = ind or ""
  local t = type(v)
  if t == "string" then return string.format("%q", v) end
  if t ~= "table" then return tostring(v) end
  local inner, parts = ind .. "  ", {}
  local n = #v
  for i = 1, n do parts[#parts + 1] = inner .. ser(v[i], inner) end
  local keys = {}
  for k in pairs(v) do
    if type(k) ~= "number" or k < 1 or k > n then keys[#keys + 1] = k end
  end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for _, k in ipairs(keys) do
    local key = (type(k) == "string" and k:match("^[%a_][%w_]*$")) and k or ("[" .. ser(k) .. "]")
    parts[#parts + 1] = inner .. key .. " = " .. ser(v[k], inner)
  end
  if #parts == 0 then return "{}" end
  return "{\n" .. table.concat(parts, ",\n") .. "\n" .. ind .. "}"
end

local function read_file(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

local function write_file(path, body)
  local tmp = path .. ".tmp"
  local f = io.open(tmp, "w")
  if not f then
    os.execute("mkdir -p '" .. DIR .. "'")
    f = io.open(tmp, "w")
    if not f then error("can't write " .. tmp, 0) end
  end
  f:write(body)
  f:close()
  assert(os.rename(tmp, path))
end

local function load_table(path)
  local chunk = loadfile(path)
  if not chunk then return nil end
  local ok, t = pcall(chunk)
  return ok and type(t) == "table" and t or nil
end

-- ── capture ─────────────────────────────────────────────────────────────

local function claude_info(pid)
  local s = pid and read_file(HOME .. "/.claude/sessions/" .. pid .. ".json")
  if not s then return nil end
  return {
    id          = s:match('"sessionId"%s*:%s*"([^"]+)"'),
    name        = s:match('"name"%s*:%s*"([^"]+)"'),
    name_source = s:match('"nameSource"%s*:%s*"([^"]+)"'),
  }
end

local function capture_block(session_id, b)
  local pane = { label = b.label, flavor = b.flavor }
  if b.creator_name ~= TERMINAL then return pane end

  local p = rex.block.call(TERMINAL, "process", { session_id = session_id, block_id = b.block_id })
  local fg = p and p.foreground or {}
  local shell = p and p.ancestors and p.ancestors[1] or {}
  pane.cwd = fg.cwd or shell.cwd
  if not pane.cwd then
    local w = rex.block.call(TERMINAL, "pwd", { session_id = session_id, block_id = b.block_id })
    local url = w and w.pwd
    if url then
      pane.cwd = url:gsub("^file://[^/]*", ""):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
    end
  end

  local name = fg.name or ""
  local argv0 = fg.argv0 or name
  if name == "claude.exe" or argv0 == "claude" or name == "claude" then
    pane.claude = claude_info(fg.pid) or {}
  elseif not (SHELLS[name] or SHELLS[argv0]) and name ~= "" then
    pane.program = argv0:match("([^/]+)$") or argv0
    if pane.program:match("^[Pp]ython") and pane.cwd == HQ then pane.program = "rexboard" end
  end
  return pane
end

local function capture_node(session_id, node, blocks)
  if node.split then
    return {
      split  = node.split.direction,
      ratio  = node.split.ratio,
      before = capture_node(session_id, node.split.before, blocks),
      after  = capture_node(session_id, node.split.after, blocks),
    }
  end
  local b = blocks[node.block_id]
  if not b then return { pane = { flavor = SHELL } } end
  return { pane = capture_block(session_id, b) }
end

function M.capture()
  local status = rex.call("server.status")
  local snap = {
    instance   = status.instance_id,
    started_at = status.started_at,
    sessions   = {},
  }
  local stats = { sessions = 0, panes = 0, claudes = 0 }

  for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do
    pcall(rex.call, "session.attach", { session_id = s.session_id })
    local ok, view = pcall(rex.call, "session.view", { session_id = s.session_id })
    if ok and view then
      local sess = { label = s.label, windows = {} }
      for _, w in ipairs(view.windows or {}) do
        local tiled
        for _, layer in ipairs(w.layers or {}) do
          if layer.kind == "tiled" then tiled = layer end
        end
        if tiled and tiled.layout then
          local blocks = {}
          for _, b in ipairs(tiled.blocks or {}) do blocks[b.block_id] = b end
          sess.windows[#sess.windows + 1] = {
            label  = w.label,
            active = (w.window_id == view.active_window_id) or nil,
            layout = capture_node(s.session_id, tiled.layout, blocks),
          }
        end
      end
      snap.sessions[#snap.sessions + 1] = sess
      stats.sessions = stats.sessions + 1
    end
  end

  local function count(node)
    if node.pane then
      stats.panes = stats.panes + 1
      if node.pane.claude then stats.claudes = stats.claudes + 1 end
    else count(node.before); count(node.after) end
  end
  for _, s in ipairs(snap.sessions) do
    for _, w in ipairs(s.windows) do count(w.layout) end
  end
  return snap, stats
end

-- ── save ────────────────────────────────────────────────────────────────

local last_body -- skip the write when nothing changed since the last save

function M.save()
  local snap, stats = M.capture()
  if stats.sessions == 0 then return "nothing to save" end

  local body = "return " .. ser(snap) .. "\n"
  if body == last_body then return "unchanged" end
  write_file(DIR .. "/" .. snap.instance .. ".lua", body)
  last_body = body

  local index = load_table(INDEX) or {}
  local entry = {
    instance = snap.instance, started_at = snap.started_at, saved_at = os.time(),
    sessions = stats.sessions, panes = stats.panes, claudes = stats.claudes,
  }
  local kept = { entry }
  for _, e in ipairs(index) do
    if e.instance ~= snap.instance then
      if #kept < KEEP then kept[#kept + 1] = e
      else os.remove(DIR .. "/" .. e.instance .. ".lua") end
    end
  end
  write_file(INDEX, "return " .. ser(kept) .. "\n")
  return string.format("saved %d sessions, %d panes, %d claudes", stats.sessions, stats.panes, stats.claudes)
end

-- ── restore ─────────────────────────────────────────────────────────────

local function sh_quote(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

local function pane_input(pane)
  local c = pane.claude
  if c then
    if not c.id then return "claude --resume ", false end -- typed, not run: pick one
    local cmd = "claude --resume " .. c.id
    if c.name_source == "user" and c.name then cmd = cmd .. " -n " .. sh_quote(c.name) end
    return cmd, true
  end
  if pane.program == "rexboard" then return HQ .. "/rexboard", true end
  if pane.program and RERUN[pane.program] then return pane.program, true end
  return nil
end

local function build(node, labels)
  if node.pane then
    local pane = node.pane
    labels[#labels + 1] = pane.label or false
    local input, run = pane_input(pane)
    return rex.layout.block{
      flavor  = SHELL,
      options = {
        cwd           = pane.cwd or HOME,
        initial_input = input and (input .. (run and "\n" or "")) or nil,
      },
    }
  end
  local a = build(node.before, labels)
  local b = build(node.after, labels)
  if node.split == "vertical" then return rex.layout.vertical(node.ratio, a, b) end
  return rex.layout.horizontal(node.ratio, a, b)
end

-- A lone idle shell is what a fresh server or a stray tab looks like; not
-- worth bringing back.
local function trivial(sess)
  if #sess.windows ~= 1 then return false end
  local p = sess.windows[1].layout.pane
  return p ~= nil and not p.claude and not p.program
end

local function pick(index, current, want)
  for _, e in ipairs(index) do
    if want then
      if e.instance:sub(1, #want) == want then return e end
    elseif e.instance ~= current and (e.panes or 0) > 0 then
      return e
    end
  end
end

function M.list()
  local current = rex.call("server.status").instance_id
  local lines = {}
  for _, e in ipairs(load_table(INDEX) or {}) do
    lines[#lines + 1] = string.format("%s  %s  %d sessions, %d panes, %d claudes%s",
      e.instance:sub(1, 8), os.date("%Y-%m-%d %H:%M", e.saved_at),
      e.sessions or 0, e.panes or 0, e.claudes or 0,
      e.instance == current and "  (this server)" or "")
  end
  return #lines > 0 and table.concat(lines, "\n") or "no snapshots yet"
end

-- opts.instance: an instance ID prefix (default: the newest other server)
-- opts.dry_run:  describe what would be created, change nothing
-- opts.all:      also restore lone idle shells
function M.restore(opts)
  opts = opts or {}
  local current = rex.call("server.status").instance_id
  local entry = pick(load_table(INDEX) or {}, current, opts.instance)
  if not entry then return "no snapshot from an earlier server to restore" end
  local snap = load_table(DIR .. "/" .. entry.instance .. ".lua")
  if not snap then return "snapshot " .. entry.instance .. " is missing or unreadable" end
  return M.apply(snap, string.format("from %s, saved %s:", entry.instance:sub(1, 8),
    os.date("%H:%M %b %d", entry.saved_at)), opts)
end

-- Rebuild the sessions in `snap` that aren't already open.
function M.apply(snap, heading, opts)
  opts = opts or {}
  local live = {}
  for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do live[s.label] = true end

  local out = { heading }
  for _, sess in ipairs(snap.sessions) do
    if live[sess.label] then
      out[#out + 1] = "  " .. sess.label .. ": already open, skipped"
    elseif #sess.windows == 0 or (trivial(sess) and not opts.all) then
      out[#out + 1] = "  " .. sess.label .. ": lone shell, skipped"
    else
      local windows, labels, actives = {}, {}, nil
      for i, w in ipairs(sess.windows) do
        labels[i] = {}
        windows[i] = { window_label = w.label, layout = build(w.layout, labels[i]) }
        if w.active then actives = i end
      end
      local claudes = 0
      local function count(n)
        if n.pane then if n.pane.claude then claudes = claudes + 1 end
        else count(n.before); count(n.after) end
      end
      for _, w in ipairs(sess.windows) do count(w.layout) end

      if opts.dry_run then
        out[#out + 1] = string.format("  %s: would create %d tabs, %d claudes", sess.label, #windows, claudes)
      else
        local s, err = rex.call("session.create", { label = sess.label, initial_windows = windows })
        if err ~= nil then
          out[#out + 1] = "  " .. sess.label .. ": FAILED " .. tostring(err)
        else
          rex.call("session.attach", { session_id = s.session_id })
          for i, w in ipairs(s.initial_windows or {}) do
            for j, block_id in ipairs(w.block_ids or {}) do
              local label = labels[i][j]
              if label and label ~= "shell" then
                pcall(rex.call, "session.set_block_label", { session_id = s.session_id, block_id = block_id, label = label })
              end
            end
          end
          local focus = s.initial_windows[actives or 1]
          if focus then
            pcall(rex.call, "session.focus_window", { session_id = s.session_id, window_id = focus.window_id })
          end
          out[#out + 1] = string.format("  %s: %d tabs, %d claudes resumed", sess.label, #windows, claudes)
        end
      end
    end
  end
  return table.concat(out, "\n")
end

return M
