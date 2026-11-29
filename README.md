# Bootstrap

Set up macOS, Ubuntu, Arch Linux, or Windows from the `main` branch.
The Bash entry selects macOS or Linux. Native Windows uses PowerShell.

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
and Oh My Zsh setup.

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

The macOS installer uses the [Brewfile](Brewfile) and application configuration in
the downloaded snapshot or local checkout. It targets Apple silicon Macs with Homebrew in
`/opt/homebrew`. Review [install-macos.sh](install-macos.sh), [dock-items.txt](dock-items.txt),
and [spaces-items.txt](spaces-items.txt) before starting. The installer reapplies
system and application preferences and renews the normal sudo session during
setup. GitHub SSH key registration may open a browser for authentication.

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
missing PowerShell, Windows Terminal, and VS Code packages together.

The installer checks out `gaopal/dotfiles` on `main` and runs its `install.ps1`
to apply WSL, VS Code, and Windows Terminal settings. The private repository
requires an authorized GitHub account. Portable Git from Scoop uses Git
Credential Manager for this checkout. Inside an Ubuntu or Arch Linux WSL
distribution, use the Linux instructions to install zsh and Oh My Zsh.

### Updating the dotfiles checkout

macOS and Windows use the `git/dotfiles` directory under the user's home.
An existing checkout must be clean and on `main` and can only be fast-forwarded
to the remote revision. Back up and move any old checkout outside that path
before retrying. The dotfiles installer backs up replaced user configuration in
`~/.dotfiles-backups/` and reports the backup location.

## Linux

- **Ubuntu 26.04 LTS (Resolute Raccoon)** uses APT and [packages/ubuntu.txt](packages/ubuntu.txt).
  Enable the standard Ubuntu repositories, including Universe. The `fd-find`
  and `bat` packages provide `fdfind` and `batcat`, respectively
- **Arch Linux** uses [packages/archlinux.txt](packages/archlinux.txt) and runs
  `pacman -Syu --needed` to upgrade the system and install the selected packages
  in one transaction. Review the Arch Linux news before upgrading

After package installation, the installer sets the regular user's default login
shell to zsh if needed. When run as root, it calls the package manager directly
and sets the login shell for `gaopengfei`. If the account is missing, the installer
creates it with a home directory and zsh as its login shell. The new account has
no password or sudo permissions configured by the installer. Log out and back
in as the target user to use the new shell.
Verify it with `getent passwd "$(id -un)"` as that user.

Run as a regular user with `--clone-repos` on Linux to clone the repositories in
[github-repos.txt](github-repos.txt) over SSH into `~/git`. Set up GitHub SSH
access first. Existing destination paths are preserved.
