---
name: weekly-recap
description: |
  Summarize the work and projects from the previous week (Monday to Sunday):
  what shipped, what's in progress, the decisions made, meetings, loose ends,
  and which Linear tickets need closing or updating. Use on Mondays, or when
  asked "what did I do last week", "weekly recap", "weekly summary".
  Args: an optional start date (YYYY-MM-DD, the Monday) or "this week";
  add "page" to also publish the recap as a private Artifact page.
allowed-tools: Bash(python3 ~/.claude/skills/weekly-recap/scripts/gather.py:*)
---

# Weekly recap

Build a recap of one week of work from local data plus the connected tools.
Default range: last Monday through Sunday. "this week" means this Monday through today.

## 1. Gather

Run these together, in one turn:

- **Local data:** run the gatherer and save its output to the scratchpad. Then read the whole file.
  ```
  python3 ~/.claude/skills/weekly-recap/scripts/gather.py [--start YYYY-MM-DD] [--end YYYY-MM-DD] --out <scratchpad>/recap-raw.md
  ```
  It returns your Claude Code prompts grouped by project, your git commits, local-only work (uncommitted changes and unpushed branches), and your GitHub PRs. Common secret formats are redacted.
- **Workstreams:** read `~/.claude/projects/-Users-tatemccauley-Documents/memory/active-workstreams.md` for the grouping. Add any new project that took real time that week.
- **Decision log:** `search_decisions` with `since=<start>` and k=30. This is the best source for *why*.
- **Google Calendar:** `list_events` for the range, ordered by start time. Skip declined events and all-day blocks. Collapse recurring standups and 1:1s into one "Daily:" line.
- **Linear:** run each of these:
  - `list_issues` with assignee "me" and `updatedAt` = start
  - `list_issues` with creator "me" and `createdAt` = start
  - `list_issues` for the "Forward Deployed Engineers" team with state "started"

  Use the fields id, title, status, assignee, project and updatedAt.

Load any MCP tool schemas with ToolSearch first. If a source fails or isn't connected, say so in one line at the end and carry on.

## 2. Check before you write

Session prompts show what was *asked*, not what happened. Before you call anything shipped, confirm it:
- **Shipped:** a merged PR, or a commit on main.
- **In progress:** an open PR, a pushed branch, or real commits.
- **Local only:** anything in the gatherer's "uncommitted" or "unpushed" lines. Call these out, because they're easy to lose.
- If a ticket or PR number comes up in prompts, use the real state from gh or Linear, not what the prompt implied.

## 3. Write the recap

Write it in the chat as markdown, in this shape. Keep it scannable: bold lead-ins, short bullets, and real PR and ticket numbers.

```
# Week of <Mon d>–<Sun d>

**Overview:** 2–3 sentences: where the time went, the biggest things that landed, anything new that started.

## 1. <Workstream>            (one section per workstream, the busiest first)
**Shipped**
- **<thing> (#PR, Day):** what it does, in plain words.
**In progress**
- ...
**Decisions:** the week's decisions, each with its reason.

## Meetings
- **Mon:** ... (one line per day; client calls in bold)
- Daily: standups, recurring syncs

## Local-only work
- ...                      (uncommitted or unpushed work that matters; skip scratch repos)

## Linear: close or update
- **FDE-123** (In Progress): PR #140 merged Wed. Suggest: Done.
- **FDE-456** (Todo): work started on branch X. Suggest: In Progress.
- Untracked work: <thing> has no ticket. Suggest: create one.

## Loose ends going into this week
- [ ] ...

## Side projects
One short paragraph.
```

Rules:
- **Linear:** only *suggest* changes in the recap. Never edit Linear, GitHub, or anything else unless the user asks. Teammates' tickets are theirs to change, so only flag them if they look stale.
- **Secrets:** never repeat a credential, even a partial one. If a session shows a key or token was pasted, add one line at the end suggesting it be rotated, without the value.
- **Unknowns:** don't invent outcomes. If something's state is unclear, list it as a loose end with "unclear whether …".
- Leave out tool and housekeeping chatter, such as plugin installs, `/model`, and login problems, unless it took real time.
- End with any sources that failed, then a one-line offer: apply the Linear suggestions, or publish the recap as a page.

## 4. Optional page

If the args include "page", or the user asks for it afterwards, load the `artifact-design` skill. Then publish the recap as a private Artifact page using the same structure. Name the file `weekly-recap-<start>.html` in the scratchpad, so each week gets its own URL.
