# configs

The dotfiles and setup scripts for my Mac. One script installs every tool and
links every config file in this repo into place. Thus a new Mac gets the same
setup as the current one.

## Install

```sh
git clone https://github.com/21tmccauley/configs.git ~/configs
cd ~/configs
bash install.sh
bin/verify-setup
```

`install.sh` is safe to run again. Each step does a check first. Then it
changes only the things that are not in place. `bin/verify-setup` reads the result and tells you
what to fix. Its exit status is the number of failures.

The config files are symlinks into this repo. When a tool changes its own
config, the change shows in `git status` here.

## The tools and why I use them

All the tools come from Homebrew. `brew/Brewfile` is the full list, with one
comment for each entry.

### Terminal

- **Ghostty** (`ghostty/`) is the terminal. It is fast and native on macOS,
  and it shows images inline.
- **Rex** (`rex/`) is the multiplexer that I use to run many Claude Code
  sessions at the same time. Each project gets its own session, and the
  sidebar shows which agent waits for me.
  - `rex/hq/` holds a coordinator session and `rexboard`, a live status board
    for all sessions.
  - `autosave.lua` saves the layout every 30 seconds. Thus a server restart
    does not lose my sessions.
- **Zellij** (`zellij/`) is the multiplexer for plain terminal work. The
  `dev` shell function opens a layout with an editor, a file manager, and a
  git tab.

### Shell

- **zsh** with Oh My Zsh (`zsh/`). Starship, zoxide, and fzf load from a
  cache file. This keeps the start time of a new shell short.
- **Starship** (`starship/`) draws the prompt. It shows the git branch and the
  language version, and it works the same in each shell.
- **zoxide** replaces `cd`. It learns the folders that I use most.
- **fzf** gives fuzzy search for files, folders, and shell history.
- **eza**, **bat**, and **dust** replace `ls`, `cat`, and `du`. They add
  color, icons, and syntax highlighting.

### Editor and TUI apps

- **Helix** (`helix/`) is my editor. It has language servers and multiple
  cursors with no plugins to manage.
- **Yazi** (`yazi/`) is a file manager in the terminal, with previews.
- **lazygit** (`lazygit/`) is a git interface in the terminal. With it, I stage
  part of a file or do a rebase faster than with the git CLI.
- **btop** (`btop/`) shows CPU, memory, and GPU use.

### Theme

Every tool uses Catppuccin Mocha. When I change the theme, I change it in
each tool folder: Ghostty, Starship, Zellij, Helix, bat, btop, Yazi, lazygit,
and the fzf colors in `zsh/.zshrc`.

### Git

Git selects my identity from the folder that a repo is in (`git/`). Personal
work and Paramify work use one account. Each client engagement has its own
email, SSH key, and GitHub account.

- `.gitconfig` holds the `includeIf` rules. `useConfigOnly` stops a commit
  when no rule matches. Git does not guess the identity.
- `hooks/pre-push` stops a push when the commit email does not agree with the
  account for that remote.
- `bin/add-engagement` adds a new client in one command: the identity file,
  the SSH key, and the SSH alias.

### Claude Code

`claude/` holds my settings, my global `CLAUDE.md`, and the skills that I
wrote. `ccstatusline/` configures the status line. It shows cost and the
cache hit rate for the session.

### Other files

- `macos/defaults.sh` sets macOS preferences.
- `ghostty/shaders/` holds background shaders for Ghostty.
- `bin/standby` draws animated patterns in the terminal.
- `stormy/` configures a small weather CLI.

## Not in this repo

- Secrets and API keys. Each tool reads its keys from the macOS Keychain or
  from a local `.env` file.
- Skills that the Claude app syncs by itself, and some local-only skills.
  `.gitignore` lists them.
