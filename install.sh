#!/bin/bash
# Bootstrap a fresh Mac: install every tool and symlink every config in this repo.
# Safe to re-run — each step is idempotent.
set -e

CONFIGS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "==> Installing Homebrew..."
if ! command -v brew &>/dev/null; then
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

# Add Homebrew to PATH for Apple Silicon
if [ -x "/opt/homebrew/bin/brew" ]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
fi

echo "==> Tapping and trusting third-party taps..."
# Homebrew 6 refuses to load formulae/casks from non-official taps until they
# are trusted, which would stop the `brew bundle install` below. Tapping has to
# happen first so the formula names resolve. Keep both lists in sync with the
# tap entries in brew/Brewfile.
for t in 21tmccauley/tap boolean-maybe/tap charmbracelet/tap derailed/k9s \
         devenjarvis/tap hashicorp/tap; do
  brew tap "$t"
done

brew trust --formula \
  21tmccauley/tap/paramify-fetchers \
  21tmccauley/tap/pfy \
  boolean-maybe/tap/tiki \
  charmbracelet/tap/crush \
  derailed/k9s/k9s \
  hashicorp/tap/terraform
brew trust --cask devenjarvis/tap/lathe

echo "==> Installing Homebrew packages..."
brew bundle install --file="$CONFIGS_DIR/brew/Brewfile"

echo "==> Installing Oh My Zsh..."
if [ ! -d "$HOME/.oh-my-zsh" ]; then
  sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
fi

echo "==> Installing Oh My Zsh plugins..."
ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"

if [ ! -d "$ZSH_CUSTOM/plugins/zsh-autosuggestions" ]; then
  git clone https://github.com/zsh-users/zsh-autosuggestions "$ZSH_CUSTOM/plugins/zsh-autosuggestions"
fi

if [ ! -d "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting" ]; then
  git clone https://github.com/zsh-users/zsh-syntax-highlighting "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting"
fi

echo "==> Symlinking dotfiles..."
ln -sf "$CONFIGS_DIR/zsh/.zshrc" "$HOME/.zshrc"
ln -sf "$CONFIGS_DIR/zsh/.zprofile" "$HOME/.zprofile"
[ -f "$CONFIGS_DIR/git/.gitconfig" ] && ln -sf "$CONFIGS_DIR/git/.gitconfig" "$HOME/.gitconfig"

# Git identity: the per-directory rules in .gitconfig point at these, and
# `user.useConfigOnly` makes a missing one fail every commit rather than fall
# back to a guessed identity. Link them before anything tries to commit.
mkdir -p "$HOME/.config/git" "$HOME/.local/bin"
for f in "$CONFIGS_DIR"/git/id-* "$CONFIGS_DIR/git/identity-map" "$CONFIGS_DIR/git/ignore"; do
  [ -f "$f" ] && ln -sf "$f" "$HOME/.config/git/$(basename "$f")"
done
ln -sfn "$CONFIGS_DIR/git/hooks" "$HOME/.config/git/hooks"
ln -sf "$CONFIGS_DIR/bin/add-engagement" "$HOME/.local/bin/add-engagement"

mkdir -p "$HOME/.config/ghostty" "$HOME/.config/stormy"
ln -sf "$CONFIGS_DIR/starship/starship.toml" "$HOME/.config/starship.toml"
ln -sf "$CONFIGS_DIR/ghostty/config" "$HOME/.config/ghostty/config"
ln -sf "$CONFIGS_DIR/stormy/stormy.toml" "$HOME/.config/stormy/stormy.toml"

# Whole-directory symlinks for multi-file tool configs (theme/, flavors/, layouts/).
# -n keeps re-runs idempotent (treats an existing symlink as a file, not a dir to nest into).
mkdir -p "$HOME/.config"
for tool in lazygit zellij helix bat btop yazi rex; do
  ln -sfn "$CONFIGS_DIR/$tool" "$HOME/.config/$tool"
done

echo "==> Symlinking Claude Code config..."
# Claude Code rewrites settings.json itself (changing model, toggling a plugin).
# That normally follows the symlink and lands in the repo, which is what we
# want, but an app that replaces the file instead of writing through it would
# leave a real file here — so never overwrite one silently.
link_or_back_up() {
  target="$1"; source="$2"
  if [ -e "$target" ] && [ ! -L "$target" ]; then
    mv "$target" "$target.bak.$(date +%Y%m%d%H%M%S)"
    echo "    kept existing $(basename "$target") as a .bak before linking"
  fi
  rm -rf "$target"
  ln -sfn "$source" "$target"
}

mkdir -p "$HOME/.claude"
for f in settings.json settings.local.json CLAUDE.md; do
  [ -f "$CONFIGS_DIR/claude/$f" ] && link_or_back_up "$HOME/.claude/$f" "$CONFIGS_DIR/claude/$f"
done
# Skills cloned from other people's repos are submodules (see .gitmodules).
git -C "$CONFIGS_DIR" submodule update --init --quiet
link_or_back_up "$HOME/.claude/skills" "$CONFIGS_DIR/claude/skills"
link_or_back_up "$HOME/.config/ccstatusline" "$CONFIGS_DIR/ccstatusline"

echo "==> Installing fzf key bindings..."
"$(brew --prefix)/opt/fzf/install" --key-bindings --completion --no-update-rc --no-bash --no-fish

echo "==> Installing Node LTS via nvm..."
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
nvm install --lts
nvm alias default lts/*

echo "==> Installing Python CLI tools via uv..."
# `uv` is not a valid Brewfile directive, so install uv-managed tools here.
# `uv tool install` is idempotent (no-ops if already present).
uv tool install gcalcli   # Google Calendar CLI
uv tool install ruff      # Python linter/formatter
uv tool install ty        # Python type checker

echo "==> Installing Go tools..."
# Language servers that ship as Go modules rather than formulae.
go install github.com/mrjosh/helm-ls@latest
go install github.com/hashicorp/terraform-ls@latest

echo "==> Applying macOS defaults..."
bash "$CONFIGS_DIR/macos/defaults.sh"

echo ""
echo "Done! Next steps:"
echo "  • Restart your terminal (or run: source ~/.zshrc)"
echo "  • Set the terminal font to 'JetBrainsMono Nerd Font' for icons"
echo "  • Run 'dev' to open the Zellij IDE workspace (yazi + Helix + lazygit)"
echo ""
echo "Still manual — nothing here carries credentials or local state:"
echo "  • ~/.ssh/config + the id_* keys it names — copy by hand, or re-run"
echo "    add-engagement per engagement and re-register the new public keys."
echo "    The gitconfig rewrites github URLs through those aliases, so without"
echo "    them every push fails and commits are stamped by the wrong account."
echo "  • gh auth login          (also the git credential helper)"
echo "  • aws configure          then: aws eks update-kubeconfig --name paramify-demo --region us-east-1"
echo "  • az login / gcloud auth login / fly auth login"
echo "  • ollama pull <models>   (models are not synced)"
echo "  • Claude Code state that is NOT in this repo: ~/.claude.json (MCP"
echo "    servers + per-project state) and ~/.claude/projects/*/memory/."
echo "    Restore both from the migration bundle. The SessionEnd hook also"
echo "    needs ~/Documents/claude-mcp cloned and its .venv built."
echo "  • GUI apps not in the Brewfile: Ghostty, Cursor, Raycast, Docker Desktop, Slack"
echo ""
echo "Then check the result:  ~/configs/bin/verify-setup"
echo "  It exits non-zero with one line per problem and what to do about it."
