# Bootstrap

Set up an installed macOS, Ubuntu, or Arch Linux system from the `main` branch.
The installer selects the platform automatically.

## Run the installer

Clone this repository, then run the installer as your regular user with sudo access.

```sh
git clone --branch main --single-branch https://github.com/gaopal/bootstrap.git
cd bootstrap
bash install.sh
```

On Linux, preview package installation and the login shell change with
`bash install.sh --dry-run`.

## macOS

The macOS installer uses the [Brewfile](Brewfile) and application configuration in
the current checkout. It targets Apple silicon Macs with Homebrew in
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

After package installation, the installer sets the current user's default login
shell to zsh. It skips that step if the user already uses zsh. Log out and back
in to use the new shell. Verify it with `getent passwd "$(id -un)"`.

Add `--clone-repos` on Linux to clone the repositories in
[github-repos.txt](github-repos.txt) over SSH into `~/git`. Set up GitHub SSH
access first. Existing destination paths are preserved.
