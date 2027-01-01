# The personal build

`personal/win-build-next` is upstream's `main` with the branches in `FEATURES` merged in, plus one commit of its own:
`electron-builder.yml` packs through `scripts/after-pack-personal.mjs`, which leaves `app-update.yml` out of the build, so
the app never asks the project's releases for an update and never replaces itself with a build that lacks these changes.

This branch is for one person's own machine. Never push it upstream, never merge it into a pull request.

## Update and rebuild

```
bash personal/update-and-build.sh
```

merges upstream's `main` and the branches in `FEATURES` into this branch, installs what the lockfile asks for when it
changed, builds `release/OpenMausBot-<version>-setup.exe`, closes the running app, installs the build for this user over
the copy in `%LOCALAPPDATA%\Programs\openmausbot` (the same identity as the official app, so the data stays where it is),
backs up `~/.openmausbot` and `%APPDATA%\openmausbot` first, and starts the app again. About half an hour, most of it the
build. `--no-install` only builds; `--no-main` leaves upstream's `main` alone.

What stops it, and what to do:

- **A merge conflicts.** Nothing is forced. Merge by hand, resolve, commit, run it again.
- **`pnpm` is not on PATH.** Set `PNPM_BIN` to the folder that holds it.
- **The CUA driver download times out** (`build:cua:win`, a GitHub release). Download
  `cua-driver-rs-<version>-windows-x86_64-binary.zip` from `https://github.com/trycua/cua/releases/tag/cua-driver-rs-v<version>`
  by hand and unpack it into `node_modules/.cache/openmausbot/cua-driver-<version>-win/`; the version is the one
  `package.json` pins for `@trycua/cua-driver`.
- **The push to the fork is refused** (`workflow` scope): the branch is still safe in its worktree.

## Where things live

- The installed app: `%LOCALAPPDATA%\Programs\openmausbot\OpenMausBot.exe`. The Start Menu shortcut, the autostart entry
  and the `openmausbot://` handler point there.
- Which commit an installed build came from: `%LOCALAPPDATA%\Programs\openmausbot\resources\personal-build.json`.
- Backups made before each install: `../omb-backups/<date>-before-<version>/`.
- The official installer would replace this build, since both have the same identity: if that happens, run
  `personal/update-and-build.sh` again.
