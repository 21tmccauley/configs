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
