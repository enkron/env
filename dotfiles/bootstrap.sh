#!/bin/sh

REPOS_HOME="${HOME}/rps/github.com/enkron"

log() {
    case "$1" in
        info)
            printf "\033[1;32minfo:\033[0m %s\n" "$2"
            ;;
        warning)
            printf "\033[1;33mwarning:\033[0m %s\n" "$2"
            ;;
        error)
            printf "\033[1;31merror:\033[0m %s\n" "$2"
            ;;
        *)
            printf "\033[1;37mdebug:\033[0m %s\n" "$2"
            ;;
    esac
}

install_nix() {
    curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | \
        sh -s -- install --determinate --no-confirm
}

# As of Determinate Systems 3.6.2 version installer requires login to the
# Flakehub account to upgrade the nix version using the `sudo determinate-nixd upgrade`
# command. This function is a workaround to upgrade nix.
# https://manual.determinate.systems/installation/upgrading
upgrade_nix() {
    if ! command -v nix >/dev/null 2>&1; then
        log error "nix is not installed, cannot upgrade"
        exit 1
    fi

    log info "Upgrading nix"
    # Update 7.X.2025: a corresponding workaround for the anonymous upgrades is merged, therefore
    # it's now possible to upgrade Determinate Nix using standard method.
    #sudo rm /nix/receipt.json && install_nix
    sudo determinate-nixd upgrade
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --upgrade-nix)
            upgrade_nix
            exit 0
            ;;
        *)
            log error "Unknown option: $1"
            exit 1
            ;;
    esac
    shift
done

if [ -d "${REPOS_HOME}/env" ]; then
    log warning "env repository already exists, skipping clone step"
else
    # Check if the repository is accessible by ssh, clone the https endpoint otherwise
    log info "Cloning env repository"
    ssh -T git@github.com >/dev/null 2>&1; if [ $? -eq '1' ]; then
        git clone git@github.com:enkron/env.git "${REPOS_HOME}/env"
    else
        git clone https://github.com/enkron/env.git "${REPOS_HOME}/env"
    fi
fi

if [ "$(uname -s)" = 'Darwin' ]; then
    # Add link to the Icloud storage on the filesystem
    log info "Adding link to the Icloud storage on the filesystem"
    ln -sf "${HOME}/Library/Mobile Documents/com~apple~CloudDocs" "${HOME}/icloud"

    # Disable MacOS press and hold feature in the Cursor app to allow
    # continuous key movement in Vim mode
    if command -v cursor >/dev/null 2>&1; then
        cursor_config_path="${HOME}/Library/Application Support/Cursor/User"

        log info "Disabling MacOS press and hold feature in the Cursor app"
        defaults write "$(osascript -e 'id of app "Cursor"')" ApplePressAndHoldEnabled -bool false

        log info "Linking Cursor keybindings"
        ln -sf "${REPOS_HOME}/env/dotfiles/cursor/keybindings.json" "${cursor_config_path}/keybindings.json"

        log info "Linking Cursor settings"
        ln -sf "${REPOS_HOME}/env/dotfiles/cursor/settings.json" "${cursor_config_path}/settings.json"
    fi

    # Setup zshrc file in the user's home
    log info "Linking zshrc"
    ln -sf "${REPOS_HOME}/env/dotfiles/Darwin/zshrc" "${HOME}/.zshrc"

    # Emacs-style keys (^M, ^I, ^[, ^W, ^U, M-f, M-b) in native text fields. Copied, not linked:
    # AppKit ignores a symlinked DefaultKeyBinding.dict, so re-run this after editing it. The rm
    # drops an old symlink, which cp would otherwise follow back onto the repo file
    log info "Installing Cocoa key bindings"
    mkdir -p "${HOME}/Library/KeyBindings"
    rm -f "${HOME}/Library/KeyBindings/DefaultKeyBinding.dict"
    cp "${REPOS_HOME}/env/dotfiles/Darwin/DefaultKeyBinding.dict" \
        "${HOME}/Library/KeyBindings/DefaultKeyBinding.dict"

    log info "Installing fonts"
    # Setup "Hack" font family
    cp -R "${REPOS_HOME}/env/fonts/hack-v3.003-ttf" "${HOME}/Library/Fonts/Hack"
fi

if [ "$(uname -s)" = 'Linux' ]; then
    if command -v cursor >/dev/null 2>&1; then
        cursor_config_path="${HOME}/.config/Cursor/User"

        log info "Linking Cursor keybindings"
        ln -sf "${REPOS_HOME}/env/dotfiles/cursor/keybindings.json" "${cursor_config_path}/keybindings.json"

        log info "Linking Cursor settings"
        ln -sf "${REPOS_HOME}/env/dotfiles/cursor/settings.json" "${cursor_config_path}/settings.json"
    fi
fi

log info "Linking Git configuration"
ln -sf "${REPOS_HOME}/env/dotfiles/gitconfig" "${HOME}/.gitconfig"

log info "Linking global Git excludes"
mkdir -p "${HOME}/.config/git"
ln -sf "${REPOS_HOME}/env/dotfiles/gitignore" "${HOME}/.config/git/ignore"

log info "Linking Vim configuration"
ln -sf "${REPOS_HOME}/env/dotfiles/vimrc" "${HOME}/.vimrc"
# -n keeps re-runs from nesting links inside an already-linked directory;
# ~/.vim/pack (live plugin clones) is deliberately not touched
mkdir -p "${HOME}/.vim"
ln -sfn "${REPOS_HOME}/env/dotfiles/vim/plugin" "${HOME}/.vim/plugin"
ln -sfn "${REPOS_HOME}/env/dotfiles/vim/after" "${HOME}/.vim/after"

if [ -d "${HOME}/.tmux/plugins/tpm" ]; then
    log warning "TPM already exists, skipping clone step"
else
    log info "Cloning Tmux Plugin Manager"
    git clone https://github.com/tmux-plugins/tpm "${HOME}/.tmux/plugins/tpm"
fi

log info "Linking Tmux configuration"
ln -sf "${REPOS_HOME}/env/dotfiles/tmux.conf" "${HOME}/.tmux.conf"

log info "Linking Zellij configuration"
mkdir -p "${HOME}/.config/zellij"
ln -sf "${REPOS_HOME}/env/dotfiles/zellij.kdl" "${HOME}/.config/zellij/config.kdl"

log info "Linking Jujutsu configuration"
mkdir -p "${HOME}/.config/jj"
ln -sf "${REPOS_HOME}/env/dotfiles/jj.toml" "${HOME}/.config/jj/config.toml"

log info "Linking Ghostty configuration"
mkdir -p "${HOME}/.config/ghostty"
ln -sf "${REPOS_HOME}/env/dotfiles/ghostty.conf" "${HOME}/.config/ghostty/config"

log info "Linking Newsboat configuration"
mkdir -p "${HOME}/.newsboat"
ln -sf "${REPOS_HOME}/env/dotfiles/newsboat/urls" "${HOME}/.newsboat/urls"
ln -sf "${REPOS_HOME}/env/dotfiles/newsboat/config" "${HOME}/.newsboat/config"

log info "Linking w3m configuration"
mkdir -p "${HOME}/.w3m"
ln -sf "${REPOS_HOME}/env/dotfiles/w3m/keymap" "${HOME}/.w3m/keymap"

log info "Linking Chawan configuration"
mkdir -p "${HOME}/.config/chawan"
ln -sf "${REPOS_HOME}/env/dotfiles/chawan/config.toml" "${HOME}/.config/chawan/config.toml"

log info "Linking yamllint configuration"
mkdir -p "${HOME}/.config/yamllint"
ln -sf "${REPOS_HOME}/env/dotfiles/yamllint.yaml" "${HOME}/.config/yamllint/config"

log info "Linking yamlfmt configuration"
mkdir -p "${HOME}/.config/yamlfmt"
ln -sf "${REPOS_HOME}/env/dotfiles/yamlfmt.yaml" "${HOME}/.config/yamlfmt/.yamlfmt"

log info "Linking kubectl preferences (kuberc)"
mkdir -p "${HOME}/.kube"
ln -sf "${REPOS_HOME}/env/dotfiles/kube/kuberc" "${HOME}/.kube/kuberc"

log info "Linking herdr configuration"
mkdir -p "${HOME}/.config/herdr"
ln -sf "${REPOS_HOME}/env/dotfiles/herdr.toml" "${HOME}/.config/herdr/config.toml"

log info "Linking Rex configuration"
mkdir -p "${HOME}/.config/rex"
ln -sf "${REPOS_HOME}/env/dotfiles/rex/init.lua" "${HOME}/.config/rex/init.lua"

log info "Linking bat configuration"
mkdir -p "${HOME}/.config/bat"
ln -sf "${REPOS_HOME}/env/dotfiles/bat/config" "${HOME}/.config/bat/config"

# Nushell configuration
if [ "$(uname -s)" = 'Darwin' ]; then
    nushell_config_path="${HOME}/Library/Application Support/nushell"
else
    nushell_config_path="${HOME}/.config/nushell"
fi
log info "Linking Nushell configuration"
mkdir -p "${nushell_config_path}"
ln -sf "${REPOS_HOME}/env/dotfiles/nushell/env.nu" "${nushell_config_path}/env.nu"
ln -sf "${REPOS_HOME}/env/dotfiles/nushell/config.nu" "${nushell_config_path}/config.nu"

log info "Linking Claude Code configuration"
mkdir -p "${HOME}/.claude"
ln -sf "${REPOS_HOME}/env/dotfiles/claude/CLAUDE.md" "${HOME}/.claude/CLAUDE.md"
ln -sf "${REPOS_HOME}/env/dotfiles/claude/settings.json" "${HOME}/.claude/settings.json"
ln -sf "${REPOS_HOME}/env/scripts/claude/statusline.sh" "${HOME}/.claude/statusline.sh"

# Herdr's Claude Code integration hook. On SessionStart it reports this
# pane's Claude session id and transcript path to the Herdr server (socket
# method pane.report_agent_session), which is what [session]
# resume_agents_on_restore in dotfiles/herdr.toml needs in order to resume
# panes into their native conversations after a server restart. It reports
# no lifecycle state: Herdr derives idle/working/blocked/done from its own
# agent-detection manifest whether or not this hook is installed.
#
# Deliberately linked as a dotfile rather than deployed with
# `herdr integration install claude`: that command bakes an absolute $HOME
# path into settings.json, which cannot be shared between macOS and Linux
# hosts. The hooks entry in dotfiles/claude/settings.json uses "$HOME"
# instead. That edit is also why the install command must not be re-run
# casually: it matches its own entry by exact command string, so it would
# append a second, absolute-path duplicate rather than update in place.
# The symlink still lets `herdr integration status` read the script's
# version, and a future `herdr integration install claude` writes through
# it, landing the upgrade in the repo as a reviewable diff.
log info "Linking Herdr's Claude Code integration hook"
mkdir -p "${HOME}/.claude/hooks"
ln -sf "${REPOS_HOME}/env/dotfiles/claude/hooks/herdr-agent-state.sh" \
    "${HOME}/.claude/hooks/herdr-agent-state.sh"

if command -v nix >/dev/null 2>&1; then
    log warning "nix already installed, skipping installation step"
else
    log info "Installing nix"
    install_nix
fi
