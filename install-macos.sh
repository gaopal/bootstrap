#!/usr/bin/env bash

# The macOS installer uses the configuration in this checkout.
if ! command -v uname >/dev/null 2>&1; then
    echo "Missing required macOS command: uname" >&2
    exit 1
fi
if [ "$(uname -s)" != Darwin ]; then
    echo "The macOS installer requires macOS." >&2
    exit 1
fi

if [ "$#" -ne 0 ]; then
    echo "The macOS installer does not accept options. Run bash install.sh --help." >&2
    exit 1
fi

# Settings
DOTFILES_REMOTE="git@github.com:gaopal/dotfiles.git"

GIT_NAME="gaopal"
GIT_EMAIL="297095+gaopal@users.noreply.github.com"

USE_SSH=1
SSH_DIR="$HOME/.ssh"
SSH_KEY_FILE="$SSH_DIR/id_ed25519"
ALLOWED_SIGNERS_FILE="$SSH_DIR/allowed_signers"
GH_KEY_SCOPES="admin:public_key,admin:ssh_signing_key"
GIT_DIR="$HOME/git"
SUDOERS_FILE="/etc/sudoers.d/bootstrap-nopasswd"

set -eu

# Utils
GREEN='\033[0;32m'
NC='\033[0m' # No Color
green_echo()(echo; echo -e "==> ${GREEN}$1${NC}")

abort() {
  printf "%s\n" "$@" >&2
  exit 1
}

require_commands() {
    local command_name missing=
    for command_name in "$@"; do
        if ! command -v "$command_name" >/dev/null 2>&1; then
            missing+=" $command_name"
        fi
    done
    [ -z "$missing" ] || abort "Missing required commands:$missing"
}

add_github_key() {
    local key_type="$1" output
    if output=$(gh ssh-key add "$SSH_KEY_FILE.pub" --title "$HOSTNAME" \
        --type "$key_type" 2>&1); then
        echo "Added the $key_type key"
    elif echo "$output" | grep -qi 'already'; then
        echo "The $key_type key is already registered"
    else
        abort "$output"
    fi
}

# Fail when not using bash
if [ -z "${BASH_VERSION:-}" ]
then
  abort "Bash is required to run this script."
fi

system_commands=(bash sudo dirname scutil hostname mktemp id visudo install rm
    caffeinate sleep softwareupdate sed launchctl mkdir ssh-keygen ssh grep cat
    open defaults killall osascript plutil dscl chsh)
if [ ! -x /opt/homebrew/bin/brew ]; then
    system_commands+=(curl)
fi
require_commands "${system_commands[@]}"
BOOTSTRAP_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)" || exit 1

green_echo "STARTING MAC BOOTSTRAP SCRIPT"
echo "This script will set up command line tools, ssh, git, install all Homebrew"
echo "packages from the Brewfile, set up the Mac preferences and App preferences."

CURRENT_HOSTNAME="$(scutil --get ComputerName 2> /dev/null || hostname -s)"
read -r -p "Enter this Mac's hostname [$CURRENT_HOSTNAME]: " HOSTNAME < /dev/tty
HOSTNAME="${HOSTNAME:-$CURRENT_HOSTNAME}"

# Ask for the password upfront
echo "Your password is required for some admin work"
sudo -v

CAFFEINATE_PID=""
SUDO_KEEPALIVE_PID=""
SUDOERS_INSTALLED=""

install_passwordless_sudo() {
    local tmp
    tmp="$(mktemp)"
    printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$(id -un)" > "$tmp"

    if ! visudo -c -q -f "$tmp"; then
        rm -f "$tmp"
        abort "Refusing to install an unparseable sudoers rule"
    fi

    SUDOERS_INSTALLED="yes"
    sudo install -m 0440 -o root -g wheel "$tmp" "$SUDOERS_FILE"
    rm -f "$tmp"
}

release_privileges() {
    if [ -n "$SUDOERS_INSTALLED" ]; then
        SUDOERS_INSTALLED=""
        sudo -n rm -f "$SUDOERS_FILE" 2> /dev/null \
            || echo "WARNING: please remove $SUDOERS_FILE by hand" >&2
    fi
    [ -n "$SUDO_KEEPALIVE_PID" ] && kill "$SUDO_KEEPALIVE_PID" 2> /dev/null
    [ -n "$CAFFEINATE_PID" ] && kill "$CAFFEINATE_PID" 2> /dev/null
    return 0
}
trap release_privileges EXIT
trap 'exit 1' INT TERM

if [ -f "$SUDOERS_FILE" ]; then
    echo "Replacing the rule an interrupted run left behind"
fi
install_passwordless_sudo

sudo -k
if ! sudo -n true 2> /dev/null; then
    echo "WARNING: /etc/sudoers.d is not read, expect password prompts" >&2
    sudo rm -f "$SUDOERS_FILE"
    SUDOERS_INSTALLED=""
    sudo -v
fi

# Stay awake the whole run
caffeinate -dims -w "$$" &
CAFFEINATE_PID=$!

# Keep sudo privileges alive
(
    trap - EXIT INT TERM
    set +e
    while kill -0 "$$" 2> /dev/null; do
        sudo -n -v 2> /dev/null
        sleep 30
    done
) &
SUDO_KEEPALIVE_PID=$!

green_echo "INSTALL ALL AVAILABLE UPDATES"
sudo softwareupdate -ia --verbose

sudo scutil --set ComputerName "$HOSTNAME"
sudo scutil --set HostName "$HOSTNAME"
sudo scutil --set LocalHostName "$(echo "$HOSTNAME" \
    | sed -e 's/[^A-Za-z0-9-]/-/g' -e 's/--*/-/g' -e 's/^-//' -e 's/-$//')"

if [ "$USE_SSH" = "1" ]; then
    sudo launchctl enable system/com.openssh.sshd
    if ! sudo launchctl print system/com.openssh.sshd &> /dev/null; then
        sudo launchctl bootstrap system /System/Library/LaunchDaemons/ssh.plist
    fi
fi

green_echo "CHECK HOMEBREW STATUS"
if [ ! -x /opt/homebrew/bin/brew ]; then
    echo "Installing Homebrew..."
    homebrew_install="$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" \
        || abort "Could not download the Homebrew installer."
    NONINTERACTIVE=1 /bin/bash -c "$homebrew_install"
else
	echo "All good"
fi
[ -x /opt/homebrew/bin/brew ] || abort "Homebrew is missing from /opt/homebrew/bin/brew."
brew_env="$(/opt/homebrew/bin/brew shellenv)" || abort "Could not load the Homebrew environment."
eval "$brew_env"
require_commands brew

green_echo "UPDATE HOMEBREW"
brew update
brew upgrade --yes

green_echo "CHECK REQUIRED COMMANDS"
missing_formulae=()
for command_name in gh git; do
    if ! command -v "$command_name" >/dev/null 2>&1; then
        missing_formulae+=("$command_name")
    fi
done
if ! brew list --versions zsh >/dev/null; then
    missing_formulae+=(zsh)
fi
if [ -n "${missing_formulae[0]:-}" ]; then
    brew install "${missing_formulae[@]}"
fi
require_commands gh git
brew_zsh="$(brew --prefix zsh)" || abort "Could not find the Homebrew zsh prefix."
[ -x "$brew_zsh/bin/zsh" ] || abort "Homebrew zsh was not installed."

mkdir -p "$SSH_DIR"

green_echo "CHECKING SSH KEY PAIR"
if [ ! -f "$SSH_KEY_FILE" ]; then
    echo "Creating a new Ed25519 SSH key pair"
    ssh-keygen -t ed25519 -f "$SSH_KEY_FILE" -q -N "" -C "$USER@$HOSTNAME"
else
    echo "All good"
fi

green_echo "CHECKING GITHUB CLI AUTHENTICATION"
if ! gh auth status --hostname github.com &> /dev/null; then
    # Ask for the key scopes up front so a fresh Mac needs only one login
    echo "Logging in to GitHub"
    gh auth login --hostname github.com --git-protocol ssh --web \
        --skip-ssh-key --scopes "$GH_KEY_SCOPES"
else
    echo "All good"
fi

green_echo "CHECKING GITHUB SSH HOST KEYS"
if ! ssh-keygen -F "github.com" -f "$SSH_DIR/known_hosts" &> /dev/null; then
    echo "Adding GitHub's host keys to $SSH_DIR/known_hosts"
    gh api meta --jq '.ssh_keys[]' \
        | sed 's/^/github.com /' >> "$SSH_DIR/known_hosts"
else
    echo "All good"
fi

green_echo "CHECKING GITHUB SSH ACCESS"
if ssh -o BatchMode=yes -o IdentitiesOnly=yes -i "$SSH_KEY_FILE" \
    -T git@github.com 2>&1 | grep -q 'success'; then
    echo "All good"
else
    echo "Registering this machine's public key with GitHub"

    # Only needed when we were already logged in with the default scopes
    if ! gh auth status --hostname github.com 2>&1 | grep -q "'admin:public_key'"
    then
        gh auth refresh --hostname github.com --scopes "$GH_KEY_SCOPES"
    fi

    add_github_key authentication
    add_github_key signing

    # Key management is a privilege escalation, keep it off the daily token
    echo "Dropping the key-management scopes again"
    gh auth refresh --hostname github.com --remove-scopes "$GH_KEY_SCOPES"

    ssh -o BatchMode=yes -o IdentitiesOnly=yes -i "$SSH_KEY_FILE" \
        -T git@github.com 2>&1 | grep -q 'success' \
        || abort "SSH access to github.com is still not working."
fi

green_echo "CONFIGURING GIT SIGNING"
if ! git config --global --get user.email > /dev/null; then
    git config --global user.name "$GIT_NAME"
    git config --global user.email "$GIT_EMAIL"
fi
git config --global gpg.format ssh
git config --global user.signingkey "$SSH_KEY_FILE.pub"
git config --global commit.gpgsign true
git config --global gpg.ssh.allowedSignersFile "$ALLOWED_SIGNERS_FILE"

SIGNER_LINE="$GIT_EMAIL namespaces=\"git\" $(cat "$SSH_KEY_FILE.pub")"
if ! grep -qxF "$SIGNER_LINE" "$ALLOWED_SIGNERS_FILE" 2> /dev/null; then
    echo "$SIGNER_LINE" >> "$ALLOWED_SIGNERS_FILE"
fi
echo "All good"

green_echo "INSTALLING ALL HOMEBREW PACKAGES"

# mas can no longer sign in by itself, the App Store app has to do it
if brew bundle check --verbose --file "$BOOTSTRAP_DIR/Brewfile" 2> /dev/null \
    | grep -q '→ App '; then
    open -a "App Store"
    read -r -p "Press enter once you've signed in to the App Store... " _ < /dev/tty
fi

WACOM_IS_NEW=""
if ! brew list --cask wacom-tablet &> /dev/null; then
    WACOM_IS_NEW="yes"
fi

BUNDLE_FAILED=""
if ! brew bundle --no-upgrade --file "$BOOTSTRAP_DIR/Brewfile"; then
    BUNDLE_FAILED="yes"
fi
brew cleanup

# Pin Neovim if it was installed successfully
if brew list --formula neovim &> /dev/null; then
    brew pin neovim
fi

green_echo "SETTING UP XCODE"
XCODE_DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"

# A failed Brewfile entry shouldn't stop the rest of the bootstrap
if [ -d "$XCODE_DEVELOPER_DIR" ]; then
    sudo xcode-select --switch "$XCODE_DEVELOPER_DIR"
    sudo xcodebuild -license accept
    sudo xcodebuild -runFirstLaunch
else
    echo "Xcode is not installed, skipping"
fi

green_echo "SET PREFERENCES"
"$BOOTSTRAP_DIR/preferences.sh"

green_echo "SETUP THE DOCK"
cd "$BOOTSTRAP_DIR"
./dock-setup.sh
cd "$HOME"

green_echo "ASSIGN APPS TO DESKTOPS"
cd "$BOOTSTRAP_DIR"
./spaces-setup.sh
cd "$HOME"

if [ -d /Applications/Firefox.app ] || [ -d "$HOME/Applications/Firefox.app" ]; then
    green_echo "LINKING THE FIREFOX USERCHROME.CSS"
    "$BOOTSTRAP_DIR/firefox-setup.sh"
fi

if [ -d /Applications/Figma.app ] || [ -d "$HOME/Applications/Figma.app" ]; then
    green_echo "KEEPING FIGMAAGENT OUT OF THE LOGIN ITEMS"
    "$BOOTSTRAP_DIR/figma-setup.sh"
fi

green_echo "GETTING DOTFILES"
dotfiles_dir="$GIT_DIR/dotfiles"
if [ -e "$dotfiles_dir" ] || [ -L "$dotfiles_dir" ]; then
    [ -e "$dotfiles_dir/.git" ] || abort "Expected a Git checkout at $dotfiles_dir."
    origin="$(git -C "$dotfiles_dir" remote get-url origin)"
    case "$origin" in
        git@github.com:gaopal/dotfiles|git@github.com:gaopal/dotfiles.git|\
        https://github.com/gaopal/dotfiles|https://github.com/gaopal/dotfiles.git|\
        ssh://git@github.com/gaopal/dotfiles|ssh://git@github.com/gaopal/dotfiles.git) ;;
        *) abort "The checkout at $dotfiles_dir has a different origin." ;;
    esac
    branch="$(git -C "$dotfiles_dir" branch --show-current)"
    changes="$(git -C "$dotfiles_dir" status --porcelain)"
    [ "$branch" = main ] && [ -z "$changes" ] \
        || abort "Use a clean main checkout at $dotfiles_dir. Back up the existing checkout before replacing it."
    git -C "$dotfiles_dir" fetch origin main
    git -C "$dotfiles_dir" merge --ff-only FETCH_HEAD
    local_commit="$(git -C "$dotfiles_dir" rev-parse HEAD)"
    remote_commit="$(git -C "$dotfiles_dir" rev-parse FETCH_HEAD)"
    [ "$local_commit" = "$remote_commit" ] \
        || abort "The checkout at $dotfiles_dir contains local commits. Use a clean checkout of origin/main."
else
    mkdir -p "$GIT_DIR"
    git clone --branch main --single-branch "$DOTFILES_REMOTE" "$dotfiles_dir"
fi

green_echo "INITIALIZING DROPBOX"
DROPBOX_INFO="$HOME/.dropbox/info.json"

# Signed in once Dropbox wrote its info file and the synced folders exist
dropbox_ready() {
    local path
    [ -f "$DROPBOX_INFO" ] || return 1
    while read -r path; do
        [ -d "$path" ] || return 1
    done < <(jq -r '.[].path' "$DROPBOX_INFO" 2> /dev/null)
}

if dropbox_ready; then
    echo "All good"
elif open -a Dropbox 2> /dev/null; then
    echo "Waiting for the Dropbox sign-in (press enter to skip)"
    until dropbox_ready; do
        if read -r -t 5 _ < /dev/tty; then
            echo "Skipping, Dropbox folders won't be linked"
            break
        fi
    done
else
    echo "Could not open Dropbox, skipping Dropbox setup"
fi

MAIL_FAILED=""
if command -v bw &> /dev/null && command -v jq &> /dev/null; then
    green_echo "SETTING UP THE MAIL ACCOUNTS"
    if ! "$BOOTSTRAP_DIR/mail-setup.sh"; then
        MAIL_FAILED="yes"
    fi
fi

green_echo "INSTALLING DOTFILE CONFIGS"
[ -f "$dotfiles_dir/install.sh" ] || abort "The macOS dotfiles installer is missing from $dotfiles_dir."
/bin/bash "$dotfiles_dir/install.sh"

green_echo "SET UP ZSH AND OH MY ZSH"
username="$(id -un)"
current_shell="$(dscl . -read "/Users/$username" UserShell)" \
    || abort "Cannot look up the login shell for $username."
case "$current_shell" in
    */zsh) ;;
    *) sudo chsh -s /bin/zsh "$username" ;;
esac
/bin/bash "$BOOTSTRAP_DIR/setup-oh-my-zsh.sh"

if command -v skhd &> /dev/null; then
    green_echo "STARTING SKHD"
    SKHD_PLIST="$HOME/Library/LaunchAgents/com.koekeishiya.skhd.plist"

    # --restart-service only works on a loaded service, --start-service loads it
    skhd_start() {
        if launchctl print "gui/$(id -u)/com.koekeishiya.skhd" &> /dev/null; then
            skhd --restart-service
        else
            skhd --start-service
        fi
    }

    [ -f "$SKHD_PLIST" ] || skhd --install-service
    skhd_start

    # skhd needs Accessibility access, which only the user can grant
    sleep 2
    if ! pgrep -x skhd &> /dev/null; then
        echo "Allow skhd under Accessibility (use + and Cmd+Shift+G to add"
        echo "$(readlink -f "$(command -v skhd)") if it's not listed)"
        open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        read -r -p "Press enter once skhd is allowed... " _ < /dev/tty
        skhd_start
    fi
fi

# The Wacom driver needs permissions only the user can grant, so ask once
if [ -n "$WACOM_IS_NEW" ] && brew list --cask wacom-tablet &> /dev/null; then
    green_echo "ALLOWING THE WACOM DRIVER"
    echo "Allow the Wacom entries under Accessibility"
    open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
    read -r -p "Press enter once they're allowed... " _ < /dev/tty
    echo "Allow the Wacom entries under Input Monitoring"
    open "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"
    read -r -p "Press enter once they're allowed... " _ < /dev/tty
fi

green_echo "ALL DONE"
if [ -n "$BUNDLE_FAILED" ]; then
    echo "WARNING: some Brewfile entries failed to install, see the output above," >&2
    echo "then run: brew bundle --file $BOOTSTRAP_DIR/Brewfile" >&2
fi
if [ -n "$MAIL_FAILED" ]; then
    echo "WARNING: the Mail accounts weren't set up, see the output above," >&2
    echo "then run: $BOOTSTRAP_DIR/mail-setup.sh" >&2
fi

echo "Open a new terminal window to load the new PATH and dotfiles"
echo "Restart the Mac to apply the key remapping and any newly installed drivers"
