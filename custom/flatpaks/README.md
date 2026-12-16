# Flatpak Lists

The image's full Flatpak list, in flatpak's preinstall format. It's opt-in:

- **Always installed** (every machine, every boot): Bazaar, Extension Manager,
  Mission Center and Brave, from `system_files/usr/share/flatpak/preinstall.d/`.
- **This list:** `build/40-flatpaks.sh` copies `*.preinstall` from here to
  `/usr/lib/greatlem0n-os/flatpaks/`, where flatpak doesn't read them. A fresh
  install gets only the four apps above.
- **`zest install-flatpaks`** (`custom/zest/flatpaks.just`) turns syncing on
  for that machine (marker `/etc/greatlem0n-os/flatpaks-on`), links each list
  into `/etc/flatpak/preinstall.d/` and installs it.
- **From then on, every boot** first updates the links
  (`/usr/libexec/greatlem0n-flatpak-links`, before
  `flatpak-preinstall.service`: lists added to the image get linked, renamed
  or dropped ones unlinked), then syncs the apps with the image. Apps added to
  a list install at the next boot; apps taken out of a list are uninstalled
  (if the list installed them).

Never make `/etc/flatpak/preinstall.d` itself a link: the image ships it as a
folder, and ostree then refuses every update (tested 2026-12-03).

Flatpaks aren't in the image or an ISO: they download after setup, so a
machine needs the network for them.

## File Format

INI, one `[Flatpak Preinstall NAME]` section per app:

```ini
[Flatpak Preinstall org.gnome.Calculator]
Branch=stable
```

Keys: `Install` (default true), `Branch` (default `master`, usually
`stable`), `IsRuntime` (default false), `CollectionID`. Reference:
https://docs.flatpak.org/en/latest/flatpak-command-reference.html#flatpak-preinstall

## Adding an App

1. Find its ID: `flatpak search <name>` or https://flathub.org/
2. Add a section to [`default.preinstall`](default.preinstall) (or a new
   `*.preinstall` file here; `40-flatpaks.sh` copies every one).
3. `validate-flatpaks.yml` checks on PRs that every ID exists on Flathub, by
   full ref (runtimes have several branches).
4. Update README.md's "What Makes this Image Different?" if it's worth
   mentioning.
