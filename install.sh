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

mkdir -p "$HOME/.config/ghostty" "$HOME/.config/stormy"
ln -sf "$CONFIGS_DIR/starship/starship.toml" "$HOME/.config/starship.toml"
ln -sf "$CONFIGS_DIR/ghostty/config" "$HOME/.config/ghostty/config"
ln -sf "$CONFIGS_DIR/stormy/stormy.toml" "$HOME/.config/stormy/stormy.toml"

# Whole-directory symlinks for multi-file tool configs (theme/, flavors/, layouts/).
# -n keeps re-runs idempotent (treats an existing symlink as a file, not a dir to nest into).
mkdir -p "$HOME/.config"
for tool in lazygit zellij helix bat btop yazi; do
  ln -sfn "$CONFIGS_DIR/$tool" "$HOME/.config/$tool"
done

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
uv tool install gcalcli

echo "==> Applying macOS defaults..."
bash "$CONFIGS_DIR/macos/defaults.sh"

echo ""
echo "Done! Next steps:"
echo "  • Restart your terminal (or run: source ~/.zshrc)"
echo "  • Set the terminal font to 'JetBrainsMono Nerd Font' for icons"
echo "  • Run 'dev' to open the Zellij IDE workspace (yazi + Helix + lazygit)"
