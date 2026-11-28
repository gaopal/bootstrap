# Bootstrap for Ubuntu

Use an installed Ubuntu system. Ubuntu 26.04 LTS (Resolute Raccoon) is the target baseline. The standard APT repositories, including Universe, must be enabled. To run the installer, use Bash, a regular user account with sudo access, and a checkout of the `ubuntu` branch.

After the branch is published, clone it explicitly with Git:

```sh
git clone --branch ubuntu --single-branch https://github.com/gaopal/bootstrap.git bootstrap-ubuntu
cd bootstrap-ubuntu
```

From the branch checkout, review the commands and start the installation:

```sh
bash install.sh --dry-run
bash install.sh
```

The installer refreshes APT metadata and runs `apt-get install` for
[packages.txt](packages.txt). Ubuntu packages expose `fd-find` as
`fdfind` and `bat` as `batcat`.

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
