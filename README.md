# Bootstrap

Automatically set up a new Mac from scratch.

## Run the `mac` installer

After reviewing the settings below, use this command to download and run the
installer from the `mac` branch of `gaopal/bootstrap`.

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/gaopal/bootstrap/mac/install.sh)"
```

## Before running the installer on `mac`

The `mac` branch's `Brewfile` contains the reference Mac's explicitly installed
Homebrew formulae and casks. Homebrew resolves dependencies. The Mac App Store
entries are a separate list and may require signing in to the App Store.

Review `install.sh` before running it. It uses `gaopal` for `bootstrap` and
`dotfiles`, and `gaopengfei` for `home`. It applies the configured default Git
identity when the machine has no global Git email. Make sure `$BOOTSTRAP_DIR`
points at a checkout of `mac`, since subsequent steps read the Brewfile and
scripts from that path.
Also review `dock-items.txt` and `spaces-items.txt` for your installed apps and
desktop layout. The Dock script resets existing Dock settings.

The installer runs Firefox and Figma setup when it finds the corresponding app
in `/Applications` or `~/Applications`. Dropbox setup requires the app to open,
Mail setup requires `bw` and `jq`, and the keyboard shortcut service requires
`skhd`. These are optional and can also be configured separately.

The installer opens a browser twice for a GitHub device-code prompt: once to log in
and upload this machine's SSH key, and once to hand the key-management scopes back
afterwards so the everyday token keeps only the default permissions.

Rerunning the installer reapplies system and app preferences.

The installer asks for your password once at the start, then installs a temporary
`/etc/sudoers.d/bootstrap-nopasswd` rule so the rest of the run you never have to enter
your password again.

## Customization

I recommend customizing the following files to your own needs:

- Brewfile
- `install.sh`'s settings at the top of the file
- `spaces-items.txt`, which app goes on which Desktop (Desktop number, bundle ID)
- `firefox/user.js` and `firefox/userChrome.css`, linked into every Firefox profile
  by `firefox-setup.sh` (restart Firefox to see changes)
