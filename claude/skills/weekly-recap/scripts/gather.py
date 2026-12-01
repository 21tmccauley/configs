#!/usr/bin/env python3
"""Gather the local raw material for a weekly recap.

Reads Claude Code session logs, git history and working-tree state, and
GitHub PRs for a date range, and prints one markdown report. Everything is
deterministic; the skill turns this report (plus Linear, calendar and the
decision log) into the recap.

Usage: gather.py [--start YYYY-MM-DD] [--end YYYY-MM-DD] [--out FILE]
Defaults to last Monday through Sunday. --end is exclusive.
"""

import argparse
import collections
import glob
import json
import os
import re
import subprocess
from datetime import date, datetime, timedelta

HOME = os.path.expanduser("~")
PROJECTS = os.path.join(HOME, ".claude", "projects")
SCAN_ROOTS = [os.path.join(HOME, "Documents"), os.path.join(HOME, "configs")]
AUTHOR = "tate"  # git --author regex, case-insensitive

MAX_PROMPTS_PER_SESSION = 40
MAX_PROMPT_CHARS = 240

# Prompts that are tooling, not the user's work.
NOISE_PREFIXES = (
    "You extract durable engineering/product DECISIONS",  # decision-log hook
    "This session is being continued from a previous conversation",
    "[Request interrupted",
    "Caveat: The messages below were generated",
)
NOISE_COMMANDS = {
    "/clear", "/compact", "/model", "/mcp", "/reload-plugins", "/plugin",
    "/login", "/logout", "/config", "/resume", "/status", "/cost", "/usage",
    "/context", "/exit", "/fast", "/help", "/permissions", "/hooks", "/doctor",
    "/ide", "/theme", "/memory", "/agents", "/statusline", "/rename",
}
KEEP_SOURCES = {None, "typed", "suggestion_accepted"}
KEEP_ORIGINS = {None, "human"}

# Secrets pasted into sessions must never reach the recap.
SECRET_PATTERNS = [
    re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----.*?(-----END [A-Z ]*PRIVATE KEY-----|$)", re.S),
    re.compile(r"\b(sk-[A-Za-z0-9_-]{16,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}"
               r"|xox[abprs]-[A-Za-z0-9-]{10,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{30,}"
               r"|eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,})"),
    re.compile(r"(?i)\b(bearer|token|api[_-]?key|secret|password|passwd)(\s*[:=]\s*|\s+)['\"]?[^\s'\"]{8,}"),
]


_MIXED = re.compile(r"[A-Za-z0-9+=_-]{16,}")


def _looks_random(word):
    """A long mixed-case-and-digit run anywhere in a word (keys can contain '/')."""
    if "://" in word or word.startswith(("/", "~", "./", "../")):
        return False  # URLs and paths
    for run_ in _MIXED.findall(word):
        if (any(c.islower() for c in run_) and any(c.isupper() for c in run_)
                and sum(c.isdigit() for c in run_) >= 2):
            return True
    return False


def redact(text):
    for pat in SECRET_PATTERNS:
        text = pat.sub("[REDACTED]", text)
    return re.sub(r"\S{16,}", lambda m: "[REDACTED]" if _looks_random(m.group()) else m.group(), text)


def run(cmd, cwd=None):
    try:
        r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=60)
        return r.stdout if r.returncode == 0 else ""
    except (OSError, subprocess.TimeoutExpired):
        return ""


def last_week():
    today = date.today()
    this_monday = today - timedelta(days=today.weekday())
    return this_monday - timedelta(days=7), this_monday


def local_dt(ts):
    try:
        return datetime.fromisoformat(ts.replace("Z", "+00:00")).astimezone()
    except (ValueError, AttributeError):
        return None


_repo_cache = {}


def repo_root(path):
    """Main checkout for a path, so worktrees group with their repo."""
    if path in _repo_cache:
        return _repo_cache[path]
    root = None
    if path and os.path.isdir(path):
        common = run(["git", "-C", path, "rev-parse", "--path-format=absolute", "--git-common-dir"]).strip()
        if common:
            root = os.path.dirname(common) if common.endswith("/.git") else common
    _repo_cache[path] = root
    return root


def label(path):
    root = repo_root(path)
    if root:
        return os.path.basename(root)
    if not path:
        return "unknown"
    rel = os.path.relpath(path, HOME)
    return "~" if rel == "." else rel


def prompt_text(d):
    msg = d.get("message") or {}
    c = msg.get("content")
    if isinstance(c, list):
        c = " ".join(x.get("text", "") for x in c if isinstance(x, dict) and x.get("type") == "text")
    if not isinstance(c, str):
        return None
    c = c.strip()
    if not c or c.startswith(NOISE_PREFIXES):
        return None
    if c.startswith("<"):
        m = re.search(r"<command-name>(.*?)</command-name>.*?<command-args>(.*?)</command-args>", c, re.S)
        if not m:
            return None  # system reminders, bash stdout, task notifications
        name, args = m.group(1).strip(), m.group(2).strip()
        if name in NOISE_COMMANDS:
            return None
        c = f"{name} {args}".strip()
    return " ".join(c.split())


def gather_sessions(start, end):
    """Return {project: [session dict]} for sessions with prompts in range."""
    lo = datetime.combine(start, datetime.min.time()).timestamp()
    sessions = {}
    for f in glob.glob(os.path.join(PROJECTS, "*", "*.jsonl")):
        if os.path.getmtime(f) < lo:
            continue
        s = {"id": os.path.basename(f)[:8], "title": None, "ai_title": None,
             "prompts": [], "prs": set(), "cwd": None, "branches": set()}
        try:
            fh = open(f, errors="ignore")
        except OSError:
            continue
        with fh:
            for line in fh:
                try:
                    d = json.loads(line)
                except ValueError:
                    continue
                t = d.get("type")
                if t == "custom-title":
                    s["title"] = d.get("customTitle") or d.get("title") or s["title"]
                elif t == "ai-title":
                    s["ai_title"] = d.get("aiTitle") or s["ai_title"]
                elif t == "pr-link":
                    dt = local_dt(d.get("timestamp", ""))
                    if dt and start <= dt.date() < end and d.get("prUrl"):
                        s["prs"].add(d["prUrl"])
                elif t == "user":
                    if d.get("isMeta") or d.get("isSidechain"):
                        continue
                    if d.get("promptSource") not in KEEP_SOURCES or d.get("turnOrigin") not in KEEP_ORIGINS:
                        continue
                    dt = local_dt(d.get("timestamp", ""))
                    if not dt or not (start <= dt.date() < end):
                        continue
                    text = prompt_text(d)
                    if not text:
                        continue
                    s["cwd"] = s["cwd"] or d.get("cwd")
                    if d.get("gitBranch") and d["gitBranch"] not in ("HEAD", "main", "master"):
                        s["branches"].add(d["gitBranch"])
                    s["prompts"].append((dt, redact(text)))
        if s["prompts"]:
            s["prompts"].sort()
            sessions.setdefault(label(s["cwd"]), []).append(s)
    return sessions


def find_repos(extra_paths):
    roots = set()
    for base in SCAN_ROOTS:
        for g in glob.glob(os.path.join(base, "*", ".git")) + glob.glob(os.path.join(base, "*", "*", ".git")) + glob.glob(os.path.join(base, ".git")):
            r = repo_root(os.path.dirname(g))
            if r:
                roots.add(r)
    for p in extra_paths:
        r = repo_root(p)
        if r:
            roots.add(r)
    # Shallow paths first, so commits land under the main checkout, not a second clone.
    return sorted(roots, key=lambda r: (r.count(os.sep), r))


def changed_in_range(path, rel, start, end):
    """True if a dirty path (or anything under an untracked dir) changed in range."""
    lo = datetime.combine(start, datetime.min.time()).timestamp()
    hi = datetime.combine(end, datetime.min.time()).timestamp()
    full = os.path.join(path, rel)
    try:
        if os.path.isdir(full):
            for dirpath, _, files in os.walk(full):
                for f in files:
                    if lo <= os.path.getmtime(os.path.join(dirpath, f)) < hi:
                        return True
            return False
        return lo <= os.path.getmtime(full) < hi
    except OSError:
        return False


_seen_commits = set()


def git_section(repo, start, end):
    """Commits in range, and local-only work (dirty files touched in range, unpushed branches)."""
    out = []
    log = run(["git", "-C", repo, "log", "--all", "-i", f"--author={AUTHOR}",
               f"--since={start} 00:00", f"--until={end} 00:00",
               "--format=%ad\t%h\t%D\t%s", "--date=format:%a %m-%d"])
    for line in log.splitlines():
        day, sha, refs, subj = (line.split("\t", 3) + ["", "", ""])[:4]
        if subj in _seen_commits:
            continue  # rebased onto several branches, or a second clone of the repo
        _seen_commits.add(subj)
        out.append(f"- {day} `{sha}` {redact(subj)}")

    # Work that exists only on this machine: dirty worktrees and unpushed branches.
    state = []
    wt = run(["git", "-C", repo, "worktree", "list", "--porcelain"])
    for block in wt.strip().split("\n\n"):
        fields = dict(l.split(" ", 1) for l in block.splitlines() if " " in l)
        path = fields.get("worktree")
        if not path or not os.path.isdir(path):
            continue
        status = run(["git", "-C", path, "status", "--porcelain"]).splitlines()
        status = [l for l in status if changed_in_range(path, l[3:].split(" -> ")[-1].strip('"'), start, end)]
        if status:
            untracked = sum(1 for l in status if l.startswith("??"))
            branch = fields.get("branch", "detached").replace("refs/heads/", "")
            state.append(f"- uncommitted: `{path.replace(HOME, '~')}` on `{branch}`: "
                         f"{len(status) - untracked} modified, {untracked} untracked")
    refs = run(["git", "-C", repo, "for-each-ref", "refs/heads",
                "--format=%(refname:short)\t%(upstream:short)\t%(upstream:track)\t%(committerdate:short)"])
    for line in refs.splitlines():
        name, upstream, track, when = (line.split("\t") + ["", "", ""])[:4]
        if when < str(start) or name in ("main", "master"):
            continue
        if not upstream:
            state.append(f"- unpushed branch (no upstream): `{name}` (last commit {when})")
        elif "ahead" in track:
            state.append(f"- unpushed commits: `{name}` {track} (last commit {when})")
    return out, state


def gh_json(args):
    raw = run(["gh"] + args)
    try:
        return json.loads(raw) if raw else []
    except ValueError:
        return []


def pr_section(start):
    fields = "number,title,state,repository,url,updatedAt,closedAt,isDraft,author"
    groups = [
        ("Authored, updated in range", ["search", "prs", "--author=@me", f"--updated=>={start}", "--limit", "100", "--json", fields]),
        ("Reviewed, updated in range", ["search", "prs", "--reviewed-by=@me", f"--updated=>={start}", "--limit", "50", "--json", fields]),
        ("Open, authored by me (any age)", ["search", "prs", "--author=@me", "--state=open", "--limit", "50", "--json", fields]),
        ("Open, review requested from me", ["search", "prs", "--review-requested=@me", "--state=open", "--limit", "50", "--json", fields]),
    ]
    out = []
    for heading, args in groups:
        prs = gh_json(args)
        if not prs:
            continue
        out.append(f"\n### {heading}")
        for p in sorted(prs, key=lambda p: p.get("updatedAt", ""), reverse=True):
            repo = (p.get("repository") or {}).get("nameWithOwner", "?")
            state = p.get("state", "?").lower()
            if p.get("isDraft"):
                state += ", draft"
            closed = (p.get("closedAt") or "")[:10]
            if closed.startswith("0001"):
                closed = ""  # gh reports a zero date for open PRs
            author = (p.get("author") or {}).get("login", "")
            out.append(f"- {repo}#{p['number']} [{state}{' ' + closed if closed else ''}] "
                       f"{p['title']} (by {author}, updated {p.get('updatedAt', '')[:10]})")
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--start", type=date.fromisoformat)
    ap.add_argument("--end", type=date.fromisoformat, help="exclusive")
    ap.add_argument("--out")
    a = ap.parse_args()
    start, end = last_week()
    start, end = a.start or start, a.end or (a.start + timedelta(days=7) if a.start else end)

    lines = [f"# Raw recap data: {start} to {end - timedelta(days=1)}",
             "", "Secrets matching common key patterns are replaced with [REDACTED].", ""]

    sessions = gather_sessions(start, end)
    lines.append("## Claude Code sessions (your prompts, by project)")
    for proj in sorted(sessions, key=lambda p: -sum(len(s["prompts"]) for s in sessions[p])):
        group = sorted(sessions[proj], key=lambda s: s["prompts"][0][0])
        total = sum(len(s["prompts"]) for s in group)
        lines.append(f"\n### {proj} ({len(group)} sessions, {total} prompts)")
        for s in group:
            first = s["prompts"][0][0].strftime("%a %m-%d %H:%M")
            title = s["title"] or s["ai_title"] or "untitled"
            extra = []
            if s["branches"]:
                extra.append("branches: " + ", ".join(sorted(s["branches"])))
            if s["prs"]:
                extra.append("PRs: " + ", ".join(sorted(s["prs"])))
            lines.append(f"\n**{first} · {redact(title)}** ({len(s['prompts'])} prompts"
                         + (f"; {'; '.join(extra)}" if extra else "") + ")")
            shown = s["prompts"][:MAX_PROMPTS_PER_SESSION]
            for dt, text in shown:
                if len(text) > MAX_PROMPT_CHARS:
                    text = text[:MAX_PROMPT_CHARS] + "…"
                lines.append(f"- {dt.strftime('%a %H:%M')} {text}")
            if len(s["prompts"]) > len(shown):
                lines.append(f"- … {len(s['prompts']) - len(shown)} more prompts")

    cwds = [s["cwd"] for group in sessions.values() for s in group if s["cwd"]]
    lines.append("\n## Git: your commits, and work that exists only locally")
    for repo in find_repos(cwds):
        commits, state = git_section(repo, start, end)
        if not commits and not state:
            continue
        lines.append(f"\n### {repo.replace(HOME, '~')}")
        lines.extend(commits)
        lines.extend(state)

    lines.append("\n## GitHub PRs")
    prs = pr_section(start)
    lines.extend(prs or ["- gh returned nothing (not logged in, or no PRs)"])

    text = "\n".join(lines) + "\n"
    if a.out:
        with open(a.out, "w") as fh:
            fh.write(text)
        print(f"wrote {a.out} ({len(text.splitlines())} lines)")
    else:
        print(text)


if __name__ == "__main__":
    main()
