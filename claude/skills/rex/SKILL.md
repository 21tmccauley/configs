---
name: rex
description: Read and drive other panes when Claude Code is running inside the Rex terminal multiplexer ($REX_SESSION is set). Use when the user refers to "the other pane", "the server tab", "the logs", "my tests pane", asks you to check output in another terminal, or when a long-running command (dev server, test watcher, build) should run in a visible pane instead of your own shell.
---

# Rex panes

You are inside Rex when `$REX_SESSION` is set. `rex` is on PATH and already
targets the session and pane you are running in. Rex calls panes **blocks**
and tabs **windows**. Targets (`-b`, `-w`, `-s`) accept a label, a position
(windows), or the short ID that list commands print.

## See what's there

```sh
rex block ls          # every pane in this session: window, short ID, label
rex window ls         # tabs
rex ls                # all sessions (one per project)
```

## Read another pane (read-only, always safe)

```sh
rex capture -b <block> --trim --unwrap
```

Use this when the user says "look at the error in the other pane" instead of
asking them to paste it.

## Run something in a visible pane

Prefer this over running long-lived processes in your own shell. Label the
pane so it can be found again.

```sh
rex split --label server --focus=false --keep-open -- npm run dev   # beside you
rex run   --label tests  --focus=false --keep-open -- sh -c 'make test 2>&1'  # new tab
rex run --wait -- sh -c 'go test ./...'   # blocks; exits with the command's status
rex wait --for 10m tests                  # wait for a labeled pane's command to exit
```

Commands aren't parsed by a shell: wrap pipes, `&&` or redirects in `sh -c '…'`.

## Type into a pane

```sh
rex send -b server 'rs'        # text only, no Enter
rex send-key -b server enter
rex send-key -b server ctrl+c  # interrupt
```

Only type into panes you created, or ones the user explicitly asked you to
drive. Never send input to a pane running another Claude Code session, an
editor (hx) or lazygit unless asked.

## Status

Claude Code already reports its own state to Rex (OSC 7501), so the user sees
working / blocked / done in tab headers and the Activity sidebar. You don't
need to emit anything yourself.
