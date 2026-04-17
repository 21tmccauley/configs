#!/bin/bash
# Run once after setting up a new Mac.
# Uncomment any lines you want to apply.

# ── Dock ──────────────────────────────────────────────────────────────────────
defaults write com.apple.dock autohide -bool true
# defaults write com.apple.dock tilesize -int 48
# defaults write com.apple.dock show-recents -bool false

# ── Keyboard ──────────────────────────────────────────────────────────────────
# Lower = faster. System minimum via UI is 2; 1 is faster than the slider allows.
# defaults write NSGlobalDomain KeyRepeat -int 2
# defaults write NSGlobalDomain InitialKeyRepeat -int 15
# Disable press-and-hold (enables key repeat for all keys)
# defaults write NSGlobalDomain ApplePressAndHoldEnabled -bool false

# ── Trackpad ──────────────────────────────────────────────────────────────────
# defaults write com.apple.AppleMultitouchTrackpad Clicking -bool true   # tap to click
# defaults write NSGlobalDomain com.apple.trackpad.scaling -float 0.875  # tracking speed

# ── Finder ────────────────────────────────────────────────────────────────────
# defaults write com.apple.finder ShowPathbar -bool true
# defaults write com.apple.finder ShowStatusBar -bool true
# defaults write NSGlobalDomain AppleShowAllExtensions -bool true
# defaults write com.apple.finder FXDefaultSearchScope -string "SCcf"  # search current folder

# ── Screenshots ───────────────────────────────────────────────────────────────
# defaults write com.apple.screencapture location -string "$HOME/Desktop"
# defaults write com.apple.screencapture type -string "png"
# defaults write com.apple.screencapture disable-shadow -bool true

# ── Text input ────────────────────────────────────────────────────────────────
# defaults write NSGlobalDomain NSAutomaticSpellingCorrectionEnabled -bool false
# defaults write NSGlobalDomain NSAutomaticCapitalizationEnabled -bool false
# defaults write NSGlobalDomain NSAutomaticDashSubstitutionEnabled -bool false
# defaults write NSGlobalDomain NSAutomaticQuoteSubstitutionEnabled -bool false

# ── Apply changes ─────────────────────────────────────────────────────────────
killall Dock 2>/dev/null
killall Finder 2>/dev/null

echo "macOS defaults applied."
