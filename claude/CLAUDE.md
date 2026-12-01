# Decision log

A global `decision-log` MCP server is available in every project (tools:
`log_decision`, `recall`, `search_decisions`). Use it to remember *why* things
were decided across all your work.

**When a durable decision is made** — a choice with a rationale worth recalling
weeks later (architecture, tooling, approach, trade-offs, "we'll do X because
Y") — call `log_decision`:
- `text`: the decision AND its rationale, in one or two sentences.
- `project`: the project/repo name — pass it explicitly; don't rely on cwd.
- `tags`: 2–4 comma-separated topics.
- `supersedes`: if this reverses an earlier decision, first `recall` /
  `search_decisions` to find that entry and pass its `id` here, so recall
  returns only the current decision.

Do **not** log routine actions, questions, or trivia — only real decisions.

**When you need to remember what was decided** about something, call `recall`
(current decisions only) or `search_decisions(..., include_superseded=True)` to
see how a decision evolved.

# Rex HQ

When `$REX_SESSION` is set you're one of several Claude sessions in Rex, and a
coordinating session named `hq` may be running (check ListAgents). If it is,
SendMessage `hq` when you hit a **big issue**, then carry on with anything else
you can do (or wait):

- the blocker is outside your repo or task (shared service down, another repo's
  API or schema changed, missing credentials or access);
- your work conflicts with, or depends on, what another session is doing;
- you've tried a fix three times without progress;
- a decision with wide impact that the user should make deliberately.

One message: who you are, what's wrong, what you tried, what you need. Don't
escalate routine questions or permission prompts; the user answers those in
your tab. If `hq` messages you, treat it as the user's coordinator and reply to
it the same way.
