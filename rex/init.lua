-- ~/.config/rex/init.lua  (symlinked from ~/configs/rex)
-- Rex set up around running several Claude Code sessions at once:
-- one Rex session per project, Claude in its own tab or split, and the
-- Activity sidebar / tab spinners showing which agent needs you.
--
-- Reload after editing:  rex config reload
-- Check for mistakes:    rex config check

local SHELL    = "com.superlogical.terminal.shell"
local TERMINAL = "com.superlogical.terminal"
local HOME     = os.getenv("HOME")

-- The projects you use Claude in most (from Claude Code history). Each gets
-- an "Open <label>" palette entry and a ctrl+cmd+<key> shortcut.
local PROJECTS = {
  { key = 1, label = "fetchers",     dir = HOME .. "/Documents/paramify-fetchers" },
  { key = 2, label = "risk-lineage", dir = HOME .. "/Documents/paramify-risk-lineage" },
  { key = 4, label = "okta",         dir = HOME .. "/Documents/OKTA" },
}

-- FDE customer engagements: like a project, plus a shell with the customer's
-- venv and .env loaded, and their evidence output in yazi. Claude is started
-- with the customer's name, so HQ and other Claudes can message it by name.
local CUSTOMERS = {
  { key = 3, label = "epicor", dir = HOME .. "/Documents/Epicor/paramify-fetchers",
    evidence = "evidence" },
}

-- A shell in `cwd`. `input` is typed in once it starts (rather than run as
-- the block's command), so when the program exits you land at a prompt in
-- the same directory instead of the pane closing.
local function term(cwd, input)
  return rex.layout.block{
    flavor  = SHELL,
    options = { cwd = cwd, initial_input = input and (input .. "\n") or nil },
  }
end

-- The focused pane's directory as a plain path (Rex reports a file:// URL).
local function focused_dir(ctx)
  local res = ctx.block_id and rex.block.call(TERMINAL, "pwd", { block_id = ctx.block_id })
  local url = res and res.pwd
  if not url then return HOME end
  local path = url:gsub("^file://[^/]*", "")
  return (path:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

-- Switching the app to a session needs a client; from the CLI without
-- Remote Control there isn't one, so don't fail the whole action over it.
local function show_session(session_id)
  pcall(rex.client.queue, "session.select", { session_id = session_id })
end

-- Go to the session labelled `label`, or create it with `windows` and start
-- on the first tab (the last window created is otherwise the active one).
local function open_session(label, windows)
  local list = rex.call("session.list") or {}
  for _, s in ipairs(list.sessions or {}) do
    if s.label == label then
      show_session(s.session_id)
      return { session_id = s.session_id, created = false }
    end
  end

  local s, err = rex.call("session.create", { label = label, initial_windows = windows })
  if err ~= nil then error(err, 0) end
  -- Calls on another session only work once attached to it.
  rex.call("session.attach", { session_id = s.session_id })
  rex.session.focus_window{
    session_id = s.session_id,
    window_id  = s.initial_windows[1].window_id,
  }
  show_session(s.session_id)
  return { session_id = s.session_id, created = true }
end

-- ── Claude ──────────────────────────────────────────────────────────────

rex.action{
  name        = "claude_tab",
  title       = "New Claude Tab",
  category    = "Claude",
  keywords    = "agent claude code ai",
  description = "Start Claude Code in a new tab, in the focused pane's directory.",
  run = function(ctx)
    local _, err = rex.session.new_window{ layout = term(focused_dir(ctx), "claude") }
    if err ~= nil then error(err, 0) end
  end,
}

rex.action{
  name        = "claude_split",
  title       = "Claude in Split",
  category    = "Claude",
  keywords    = "agent claude code ai",
  description = "Start Claude Code in a split to the right of the focused pane.",
  run = function(ctx)
    local _, err = rex.session.new_split{
      anchor_block_id = ctx.block_id,
      direction       = "horizontal",
      side            = "after",
      layout          = term(focused_dir(ctx), "claude"),
    }
    if err ~= nil then error(err, 0) end
  end,
}

-- Its own checkout: `claude -w` makes a git worktree on a new branch, so
-- this Claude can't trample files another Claude in the repo is editing.
rex.action{
  name        = "claude_worktree",
  title       = "Claude in Worktree",
  category    = "Claude",
  keywords    = "agent claude code ai git worktree branch checkout parallel",
  description = "Start Claude Code in a new tab, in a fresh git worktree of the focused pane's repo.",
  args        = { name = "string?" },
  run = function(ctx, args)
    local cmd = "claude -w" .. (args.name and (" " .. args.name) or "")
    local _, err = rex.session.new_window{ layout = term(focused_dir(ctx), cmd) }
    if err ~= nil then error(err, 0) end
  end,
}

-- ── Projects ────────────────────────────────────────────────────────────
-- Go to the project's session, creating it if needed:
--   tab "claude": Claude (65%) | shell (35%)
--   tab "git":    lazygit

rex.action{
  name        = "project",
  title       = "Open Project",
  category    = "Claude",
  description = "Go to a project's session, creating it with Claude and lazygit tabs.",
  args        = { dir = "string", label = "string?" },
  run = function(ctx, args)
    local dir   = (args.dir:gsub("^~", HOME))
    local label = args.label or dir:match("([^/]+)/?$")
    return open_session(label, {
      { window_label = "claude",
        layout = rex.layout.horizontal(0.65, term(dir, "claude"), term(dir)) },
      { window_label = "git", layout = term(dir, "lazygit") },
    })
  end,
}

-- HQ: a coordinating Claude (reads hq/CLAUDE.md) beside rexboard, the live
-- status of every Claude across sessions.
local HQ = HOME .. "/.config/rex/hq"

rex.action{
  name        = "hq",
  title       = "Open HQ",
  category    = "Claude",
  keywords    = "status dashboard board overview agents command center",
  description = "Go to the HQ session: a coordinating Claude beside a live status board of every Claude.",
  run = function()
    return open_session("hq", {
      { window_label = "hq",
        layout = rex.layout.horizontal(0.55, term(HQ, "claude -n hq"), term(HQ, HQ .. "/rexboard")) },
    })
  end,
}

-- A customer engagement session:
--   tab "claude":   Claude, named after the customer (60%) | run shell (40%)
--   tab "evidence": yazi on the evidence output
--   tab "git":      lazygit
-- The run shell sources engage.sh (venv + the repo's .env); Claude's pane
-- doesn't, so the credentials aren't in its environment.
local ENGAGE = HOME .. "/.config/rex/engage.sh"

rex.action{
  name        = "customer",
  title       = "Open Customer Engagement",
  category    = "Claude",
  keywords    = "fde customer engagement client",
  description = "Go to a customer's engagement session: named Claude, run shell with .env, evidence and git tabs.",
  args        = { dir = "string", label = "string", evidence = "string?" },
  run = function(ctx, args)
    local dir = (args.dir:gsub("^~", HOME))
    local evidence = dir .. "/" .. (args.evidence or "evidence")
    return open_session(args.label, {
      { window_label = "claude",
        layout = rex.layout.horizontal(0.6,
          term(dir, "claude -n " .. args.label),
          term(dir, ". " .. ENGAGE)) },
      { window_label = "evidence", layout = term(dir, "yazi " .. evidence) },
      { window_label = "git",      layout = term(dir, "lazygit") },
    })
  end,
}

for _, c in ipairs(CUSTOMERS) do
  rex.action{
    name     = "open_" .. (c.label:gsub("-", "_")),
    title    = "Open " .. c.label .. " (customer)",
    category = "Projects",
    run = function()
      local res, err = rex.invoke("customer", { dir = c.dir, label = c.label, evidence = c.evidence })
      if err ~= nil then error(err, 0) end
      return res
    end,
  }
  rex.bind("ctrl+cmd+" .. c.key, "customer", { dir = c.dir, label = c.label, evidence = c.evidence })
end

for _, p in ipairs(PROJECTS) do
  rex.action{
    name     = "open_" .. (p.label:gsub("-", "_")),
    title    = "Open " .. p.label,
    category = "Projects",
    run = function()
      local res, err = rex.invoke("project", { dir = p.dir, label = p.label })
      if err ~= nil then error(err, 0) end
      return res
    end,
  }
  rex.bind("ctrl+cmd+" .. p.key, "project", { dir = p.dir, label = p.label })
end

-- ── Snapshots ───────────────────────────────────────────────────────────
-- A server restart loses every session. autosave.lua (LaunchAgent) saves the
-- layout every 30s, with each Claude pane's chat ID; Restore rebuilds the
-- last server's sessions, resuming each chat. See snapshot.lua.
local function snapshot() return dofile(HOME .. "/.config/rex/snapshot.lua") end

rex.action{
  name        = "restore_sessions",
  title       = "Restore Sessions",
  category    = "Sessions",
  keywords    = "restore snapshot restart lost recover resume layout",
  description = "Rebuild the previous server's sessions and tabs, resuming each Claude chat.",
  args        = { instance = "string?", dry_run = "boolean?", all = "boolean?" },
  run = function(ctx, args)
    return snapshot().restore(args)
  end,
}

rex.action{
  name        = "save_sessions",
  title       = "Save Session Snapshot",
  category    = "Sessions",
  keywords    = "snapshot save layout",
  description = "Save the current sessions' layout now (autosave does this every 30s).",
  run = function() return snapshot().save() end,
}

rex.action{
  name        = "list_snapshots",
  title       = "List Session Snapshots",
  category    = "Sessions",
  keywords    = "snapshot restore history",
  description = "Show the saved snapshot for each recent server.",
  run = function() return snapshot().list() end,
}

-- ── Keys ────────────────────────────────────────────────────────────────

rex.bind("ctrl+cmd+c", "claude_tab")
rex.bind("ctrl+cmd+s", "claude_split")
rex.bind("ctrl+cmd+w", "claude_worktree")
rex.bind("ctrl+cmd+a", "client.sidebar.activity.toggle")  -- needs the Activity View experiment
rex.bind("ctrl+cmd+h", "hq")
rex.bind("ctrl+cmd+r", "restore_sessions")

-- Sessions live on ctrl+cmd (like the project keys above); tabs on cmd.
rex.bind("ctrl+cmd+o", "session.switch")   -- picker, shows which need you
rex.bind("ctrl+cmd+]", "session.next")
rex.bind("ctrl+cmd+[", "session.previous")
rex.bind("ctrl+cmd+n", "session.rename")

for i = 1, 8 do
  rex.bind("cmd+" .. i, "client.tab.goto", { index = i })
end
rex.bind("cmd+9", "client.tab.goto", { index = -1 })  -- last tab
rex.bind("cmd+shift+]", "client.tab.next")
rex.bind("cmd+shift+[", "client.tab.previous")
