# Bootstrap

Set up macOS, Ubuntu, Arch Linux, or Windows from the `main` branch.
The Bash entry selects macOS or Linux. Native Windows uses PowerShell.

## Repository layout

- `install.sh` is the macOS and Linux entry point
- `install-windows.ps1` is the standalone Windows entry point
- `platforms/macos/` contains the installer, Brewfile, application scripts, and configuration
- `platforms/linux/` contains the installer, distro package lists, and Ubuntu user-tool setup
- `scripts/` contains helpers shared across the Unix installers

## Run the installer

Run the installer as your regular user with sudo access. On Linux, you can also
run it as root.

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/gaopal/bootstrap/main/install.sh)"
```

The command uses `curl` and `tar` to download and unpack the `main` branch before
starting the installer. On Linux, it removes the temporary snapshot on exit.
On macOS, it keeps the snapshot under
`~/Library/Application Support/gaopal-bootstrap/` so Firefox can keep using
linked configuration files.

On Linux, add `-- --dry-run` to preview package installation, login shell changes,
Oh My Zsh setup, and font installation.

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/gaopal/bootstrap/main/install.sh)" -- --dry-run
```

From a local checkout, run `bash install.sh` or `bash install.sh --dry-run` on Linux.

The installer checks for the system commands needed to start, including the
Linux package manager and `sudo` when running as a regular user. The remote command needs
`curl` before it can start the installer. The installer lists missing prerequisites
and exits if it cannot install them itself.

On Ubuntu and Arch Linux, packages that provide missing commands are included
in the regular package installation. On macOS, Homebrew installs any missing
`gh`, `git`, and `zsh` together before the GitHub setup. The installer checks that the
required commands are available after installation. Linux `--dry-run` previews
the package list without installing anything.

## zsh and Oh My Zsh

macOS, Ubuntu, and Arch Linux install zsh and set it as the login shell when needed. On
macOS, an existing zsh login shell is kept, and users switching from another shell
use `/bin/zsh`. The macOS dotfiles manage Zsh startup, and bootstrap installs
Oh My Zsh without editing that configuration.

Oh My Zsh is installed in the target user's home directory by default. Linux
installations started as root run this step as `gaopengfei` so the user owns the
files. The Oh My Zsh setup reuses an existing installation and keeps the contents
of the current `.zshrc`. On Linux, a standalone setup appends a marked loader
when needed, defaulting to the `robbyrussell` theme and the `git` plugin.

## macOS

The macOS installer uses the [Brewfile](platforms/macos/Brewfile) and application configuration in
the downloaded snapshot or local checkout. It targets Apple silicon Macs with Homebrew in
`/opt/homebrew`. Review [install.sh](platforms/macos/install.sh),
[dock-items.txt](platforms/macos/config/dock-items.txt), and
[spaces-items.txt](platforms/macos/config/spaces-items.txt) before starting. The installer reapplies
system and application preferences and renews the normal sudo session during
setup. GitHub SSH key registration may open a browser for authentication.

If Firefox profiles link directly to an older local checkout, rerun
`bash platforms/macos/scripts/firefox-setup.sh` to refresh the links.

The installer runs `gaopal/dotfiles` from its `main` branch to apply user
configuration. See the checkout and backup notes below.

## Windows

Run in a regular PowerShell window for the target Windows user. From a local
checkout, run `.\install-windows.ps1 -WhatIf` to preview or
`.\install-windows.ps1` to install. To download the standalone script:

```powershell
$installer = Join-Path $env:TEMP 'gaopal-bootstrap-windows.ps1'
Invoke-WebRequest -UseBasicParsing -Uri 'https://raw.githubusercontent.com/gaopal/bootstrap/main/install-windows.ps1' -OutFile $installer
Unblock-File -LiteralPath $installer
& $installer -WhatIf
& $installer
```

Scoop is installed in `C:\work\scoop` by default. Use `-ScoopDirectory` to
choose another writable path for a first installation. The installer reuses an
existing Scoop installation. It installs Git if needed and then installs any
missing PowerShell, Windows Terminal, VS Code, and development packages together.
On x64 and ARM64 Windows, the installer uses Scoop for Rustup and the other
developer tools. ARM64 requires Windows 11 for x64-only packages such as AWS CLI
and sd. If MSVC or the Windows SDK is missing, the installer runs the signed
Microsoft Build Tools installer, which can prompt for elevation or a restart.

The Scoop package list includes Beyond Compare, Codex, Poetry, uv, Scoop Search,
the Scoop completion module, and Oh My Posh. Run `scoop-search <term>` to search directly.
In a new PowerShell session, load completions and optionally replace the built-in
`scoop search` for that session.

```powershell
Import-Module scoop-completion
. ([ScriptBlock]::Create((& scoop-search --hook | Out-String)))
```

The installer checks out `gaopal/dotfiles` on `main` and runs its `install.ps1`
to apply WSL, PowerShell, VS Code, and Windows Terminal settings. The private repository
requires an authorized GitHub account. Portable Git from Scoop uses Git
Credential Manager for this checkout. Inside an Ubuntu or Arch Linux WSL
distribution, use the Linux instructions to install zsh and Oh My Zsh.

The [optional Scoop list](platforms/windows/scoop-optional.txt) contains
additional packages from the official Main and Extras buckets. Install individual
entries with `scoop install <bucket/package>`. Enable the Extras bucket with
`scoop bucket add extras` if needed.

### Updating the dotfiles checkout

macOS, Windows, and Linux with `--clone-repos` use the `git/dotfiles` directory under the user's home.
An existing checkout must be clean and on `main` and can only be fast-forwarded
to the remote revision. Back up and move any old checkout outside that path
before retrying. The dotfiles installer backs up replaced user configuration in
`~/.dotfiles-backups/` and reports the backup location.

## Linux

- **Ubuntu 26.04 LTS (Resolute Raccoon)** uses APT and [ubuntu.txt](platforms/linux/packages/ubuntu.txt).
  Enable the standard Ubuntu repositories, including Universe. The `fd-find`
  and `bat` packages provide `fdfind` and `batcat`, respectively
- **Arch Linux** uses [archlinux.txt](platforms/linux/packages/archlinux.txt) and upgrades the
  system with `pacman -Syu --needed` before installing the Java provider and
  the remaining packages. Review the Arch Linux news before upgrading

On native Ubuntu, IntelliJ IDEA and PyCharm come from the Snap Store. Obsidian
comes from the Snap Store on amd64 and from the official AppImage on ARM64,
where the target user can launch it with `obsidian --no-sandbox` as documented
by Obsidian. Ubuntu uses no Flatpak
packages. Native Arch Linux installs the three desktop apps from its official
repositories. Ubuntu and Arch Linux running under WSL skip these desktop apps
and still install the CLI tools.

After package installation, the installer sets the regular user's default login
shell to zsh if needed. When run as root, it calls the package manager directly
and sets the login shell for `gaopengfei`. If the account is missing, the installer
creates it with a home directory and zsh as its login shell. The new account has
no password or sudo permissions configured by the installer. Log out and back
in as the target user to use the new shell.
Verify it with `getent passwd "$(id -un)"` as that user.

Linux installs Fontconfig if needed and runs the dotfiles installer with
`--fonts-only` for the target user. By default it temporarily clones the private
`gaopal/dotfiles` repository on `main` over HTTPS. The target user needs GitHub
access, including when root runs bootstrap for `gaopengfei`. The temporary
checkout is removed on exit.

To keep the repositories in [github-repos.txt](platforms/linux/github-repos.txt)
under `~/git`, run as a regular user with `--clone-repos`. Set up GitHub SSH
access first. This mode uses the persistent dotfiles checkout for fonts and
updates an existing clean checkout before installation.

The macOS and Windows installers also install the shared user fonts when they
apply dotfiles. In WSL, Linux installs fonts for Linux applications. Windows
Terminal uses fonts installed by the native Windows installer. See the
[dotfiles font instructions](https://github.com/gaopal/dotfiles#fonts) for
previews, optional locally supplied fonts, and removal.

## Development tools

All four platforms install Python 3 with pip and virtual environments, uv,
Rust with Cargo, rustfmt and Clippy, Go, Node.js with npm and TypeScript,
and Eclipse Temurin JDK 21 with Maven and Gradle. Ubuntu (including WSL) uses
the Adoptium APT repository. On x86-64 Arch Linux, bootstrap builds the
`jdk21-temurin` AUR package before installing tools that depend on Java.

The four platforms also provide aria2, AWS CLI, Codex CLI, fd, fzf, jq, Mike
Farah's yq v4, kubectl, Neovim, Poetry, ripgrep, Ruff, sd, and which. On macOS,
`which` comes with the OS. macOS installs Obsidian, IntelliJ IDEA, and PyCharm
through Homebrew, and native Windows installs them through Scoop.

On Ubuntu 26.04, `pipx` installs uv and Ruff and npm installs Codex for the
target user. The installer checks the SHA-256 digests of the upstream yq and
kubectl binaries before placing them in the user's executable directory. It reuses a
compatible Gradle or verifies and installs the official Gradle 9.2.1 distribution
under the target user's data directory. Ubuntu's packaged Gradle 4.4 predates
support for running on Java 21. Open a new shell to pick up the user tool path.

Check the toolchain after installation:

```text
python3 --version
python3 -m pip --version
uv --version
rustc --version
cargo --version
rustfmt --version
cargo clippy --version
go version
node --version
npm --version
tsc --version
javac -version
mvn --version
gradle --version
```

Use `python` in place of `python3` in Windows PowerShell. To select JDK 21 on a
Mac with several JDKs installed, set the Java home in the terminal or IDE:

```bash
export JAVA_HOME="/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home"
export PATH="$JAVA_HOME/bin:$PATH"
```
