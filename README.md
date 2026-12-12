# Active Directory Extras

A settings page for tuning Samba/winbind Active Directory idmap behavior on
Unraid, and persisting winbind's TDB databases across reboots (Unraid's OS
partition is RAM-based, so these are normally lost on every restart).

## Fork Notice / Provenance

This plugin is a continuation of the `active.directory` plugin originally
written by **Dan Landon (dlandon)**.

- The original repository
  ([`github.com/dlandon/active.directory`](https://github.com/dlandon/active.directory))
  was briefly removed from GitHub. It has since been made public again and
  **archived**, and its README now marks the plugin as deprecated and points
  to this repository as the place where development continues.
- This repository is the maintained successor. Bug fixes, new features, and
  compatibility updates for current Unraid releases land here, not upstream.
- If you are still running the original plugin, switch to this one (see
  [Installation](#installation)); the original will no longer receive updates.

This repository is not otherwise affiliated with or endorsed by the original
author beyond the pointer in the archived repository. All original copyright
and license terms are preserved.

## What it does

- Adds a settings section under **Settings → SMB** (visible only when the
  share security mode is set to Active Directory) for tuning:
  - Default idmap backend and range, and (optionally) a backend and range
    for one named domain
  - Idmap positive/negative cache time
  - Winbind cache time
- Adds `map acl inherit = yes` and `store dos attributes = yes` globally,
  and `vfs objects = acl_xattr` to every SMB share, so ACLs set from
  Windows/AD persist correctly on the underlying filesystem.
- Backs up winbind's `.tdb` databases to the flash drive on shutdown and
  restores them on startup, so AD SID↔UID/GID mappings and cached domain
  state survive a reboot instead of resetting every time.

- Recovers domain lookups on its own (see below).

### Automatic Recovery

Winbind can stop resolving domain users and groups while the server is still joined, until it is restarted. With
**Automatic Recovery** on (the default), the plugin checks this every 10 minutes (adjustable from 5 minutes to 1 hour) by
looking up the server's own computer account:

- If the lookup fails twice and the join check passes, only `winbindd` is restarted. SMB sessions stay connected.
- If the join check fails too, you get a notification. All of Samba is restarted only if **Restart Samba If Join Fails**
  is on. It is off by default: **it disconnects every SMB user**, copies in progress stop, files open over SMB can lose
  unsaved changes, and it does not help if the domain controller or network is the problem.
- Restarts are at least 30 minutes apart and at most 3 in 24 hours. Each one is logged to the syslog.

### Domain-specific idmap (optional)

The plugin always writes the default idmap backend and range (`idmap config
*`). Domain users are mapped by whatever Samba is otherwise configured with
for your domain: Unraid's own settings, or `idmap config <domain>` lines in
**SMB Extras**. **Current AD Settings** shows what Samba is actually using.

The **Domain Backend Database** and **Domain Backend Range** apply only if you
enter a **Domain Name** (your domain's NetBIOS name, the workgroup under
Settings → SMB). Leave the name empty unless you need them.

These lines are read after SMB Extras, so they override any `idmap config
<domain>` set there. Changing a domain's backend or range changes how its
users are mapped to Linux UIDs and GIDs, so files already owned by domain
users can end up with the wrong owner. Use it on a new setup, not on one that
already has data owned by domain users.

Earlier versions wrote these settings for a domain literally named `DOMAIN`,
which never matched a real domain, so they had no effect.

## Security notes

- **The Rejoin / Leave Domain password** is sent to the plugin's own endpoint and handed to `net` on stdin. It is never a command-line argument and never written to a log. (Older versions passed it through Unraid's `/update.php`, which writes every argument of the command to the syslog.)
- **TDB backups are restored as root at boot**, so the backup folder must be one only root can write to. A folder that is not owned by root, or that group or others can write to (for example one inside a writable SMB share), is not used: the default folder on the flash drive is used instead and a line is logged. The default location is the safest choice; the flash drive is only accessible to root.
- **The settings file is read, not executed.** Only the plugin's own keys are read and values containing quotes, `$`, backticks or line breaks are ignored.

## Installation

1. In Unraid, go to **Plugins → Install Plugin** and paste:
   ```
   https://raw.githubusercontent.com/joshmans/unraid-active-directory-extras/main/active.directory.plg
   ```
2. Or search for it by name in the **Apps** tab once it's listed in
   Community Applications.

## Compatibility

- Minimum Unraid version: 6.9.x
- Tested up to version: 7.4.1
- No maximum version: if an Unraid release breaks something, open an issue

## Changelog

See [`CHANGELOG.md`](./CHANGELOG.md). Its text is also shown in the `.plg`'s `<CHANGES>` block, which the build script fills in from it.

## Releasing

Add an entry at the top of `CHANGELOG.md` with the new version (`YYYY.MM.DD`, plus a letter for a second release the same day) and merge the PR. GitHub Actions then runs the tests, builds the package, publishes the GitHub release and updates the `.plg` with the version and SHA-256. Do not edit the version or hash in the `.plg` by hand.

## Contributing

Issues and PRs welcome. Please run `shellcheck` against any `.sh`/`rc.*`
scripts and `php -l` against any PHP before submitting.

## License

GPLv2, same as the original plugin.

Original copyright (C) 2023–2025 Dan Landon.

Maintenance copyright (C) 2026 Josh Mans

## Support

Open an issue on this repository
