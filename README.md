# Bootstrap

Set up an installed macOS, Ubuntu, or Arch Linux system from the `main` branch.
The installer selects the platform automatically.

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

On Linux, add `-- --dry-run` to preview package installation and the login shell
change.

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
`gh` and `git` together before the GitHub setup. The installer checks that the
required commands are available after installation. Linux `--dry-run` previews
the package list without installing anything.

## macOS

The macOS installer uses the [Brewfile](Brewfile) and application configuration in
the downloaded snapshot or local checkout. It targets Apple silicon Macs with Homebrew in
`/opt/homebrew`. Review [install-macos.sh](install-macos.sh), [dock-items.txt](dock-items.txt),
and [spaces-items.txt](spaces-items.txt) before starting. The installer reapplies
system and application preferences and temporarily grants passwordless sudo
during setup. GitHub SSH key registration may open a browser for authentication.

## Linux

- **Ubuntu 26.04 LTS (Resolute Raccoon)** uses APT and [packages/ubuntu.txt](packages/ubuntu.txt).
  Enable the standard Ubuntu repositories, including Universe. The `fd-find`
  and `bat` packages provide `fdfind` and `batcat`, respectively
- **Arch Linux** uses [packages/archlinux.txt](packages/archlinux.txt) and runs
  `pacman -Syu --needed` to upgrade the system and install the selected packages
  in one transaction. Review the Arch Linux news before upgrading

After package installation, the installer sets the regular user's default login
shell to zsh if needed. When run as root, it calls the package manager directly
and sets the login shell for `gaopal` if that account exists. If `gaopal` is absent,
package installation still runs and the installer reports that it skipped the
login shell change. Log out and back in as the target user to use the new shell.
Verify it with `getent passwd "$(id -un)"` as that user.

Run as a regular user with `--clone-repos` on Linux to clone the repositories in
[github-repos.txt](github-repos.txt) over SSH into `~/git`. Set up GitHub SSH
access first. Existing destination paths are preserved.
