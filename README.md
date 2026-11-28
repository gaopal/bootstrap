# Bootstrap for Arch Linux

Use an installed Arch Linux system with the standard pacman repositories enabled. To run the installer, use Bash, a regular user account with sudo access, and a checkout of the `archlinux` branch.

After the branch is published, clone it explicitly with Git:

```sh
git clone --branch archlinux --single-branch https://github.com/gaopal/bootstrap.git bootstrap-archlinux
cd bootstrap-archlinux
```

From the branch checkout, review the commands and start the installation:

```sh
bash install.sh --dry-run
bash install.sh
```

The installer runs `pacman -Syu --needed` with [packages.txt](packages.txt).
This refreshes the sync databases, upgrades the system and installs any
missing packages in a single transaction. Review the Arch Linux news
before the upgrade.

After the packages install successfully, the installer sets the invoking
user's login shell to zsh. It skips the change if the account already uses
zsh. Log out and back in to start the new shell. To verify the setting:

```sh
getent passwd "$(id -un)"
```

## Optional repositories

Run `bash install.sh --clone-repos` to clone the repositories listed in
[github-repos.txt](github-repos.txt) into `~/git`. Set up GitHub SSH access
before using this option. Existing destination paths are left alone.
The installer does not run the cloned repositories' setup scripts.

Add `--dry-run` to preview the package, shell, and optional clone steps.
