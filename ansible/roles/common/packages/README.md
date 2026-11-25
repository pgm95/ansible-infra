# Packages Role

System package installation from sets declared in the inventory, with lock management for unattended-upgrades.

## Purpose

Installs the package sets a host selects, plus ad-hoc extras, with optional system upgrades and APT lock handling. The role ships no package names: sets are declared in group_vars or host_vars, and nothing is installed until a host selects one.

## Features

- Named package sets declared in the inventory, selected per host
- Per-host extra packages list
- Full system upgrade with autoremove/autoclean
- Ends an unattended upgrade in progress and waits for the package lock

## Variables

- `packages_fullupgrade` - Full system upgrade (default: `false`)
- `packages_lock_timeout` - Seconds an apt task waits for the package lock (default: `60`)
- `packages_sets` - Named package lists, `{ name: [pkg, ...] }` (default: `{}`)
- `packages_install_sets` - Names of the sets this host installs (default: `[]`); a name `packages_sets` does not declare fails the play
- `packages_extra_list` - Ad-hoc per-host packages (default: `[]`)

**APT Preferences Pins** (`packages_apt_pins`, default: `{}`):

Generic mechanism for pinning package versions via `/etc/apt/preferences.d/`. Keys are package names, values are dicts with:

- `version` or `release` (exactly one) - a version glob, e.g. `"1.2.0*"`, or a suite codename, e.g. `trixie-backports`
- `priority` (optional) - Pin-Priority. Defaults to `1001` for a version pin (`>= 1001` forces apt to downgrade if a higher version is installed) and to `500` for a release pin.

A release pin at `500` puts that release level with the distribution's own for one package, so the newer version is installed and later upgrades follow that release. Nothing else on the host moves, unlike `apt -t`, which raises the whole release.

Pins land before the system upgrade task, so they protect the upgrade and any subsequent apt operations. Defensive use case: block a known-broken upstream release from being pulled by `apt full-upgrade`.

## Workflow

### Lock Handling

apt and dpkg lock with kernel file locks on files that exist permanently, so the lock cannot be seen by looking at the files. The role relies on the apt module's own wait (`packages_lock_timeout`, 60 seconds by default). Stopping the unattended-upgrades helper ends a run in progress but does not keep a new one from starting; the lock wait covers that case.

## Dependencies

None

## Notes

- Nothing is installed by default -- declare sets and select them via group_vars or host_vars
- A role that needs a package on the target installs it itself; sets are for what an operator wants on a host
- Runs in check mode, so a dry run shows packages that would be installed
- Full upgrade includes autoremove/autoclean
- Block/always pattern ensures the unattended-upgrades helper is always started again
