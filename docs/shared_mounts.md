## Share directories across agents

InBox mounts `~/.inbox/shared` at `/home/inbox/shared` with read and write access.
All agents and profiles use the same directory, including work and personal profiles.
InBox creates it when needed. Files remain on the host after a session ends.

### Use the shared directory

```bash
# Create a place for reference files, then start an agent
mkdir -p "$HOME/.inbox/shared/reference"
inbox claude -p work -n
```

Ask the agent to use `/home/inbox/shared/reference`.
The container variable `INBOX_SHARED_DIR` points to `/home/inbox/shared`.
Files, hidden files, and subdirectories are shared; new entries appear in running containers too.
Agents do not automatically load instructions from this directory.

All sessions can change or delete shared files. Keep credentials and profile-private data elsewhere.
Coordinate concurrent writes yourself. See the [security model](./security.md).

### Disable sharing for a session

```bash
# Omit the default shared mount for this launch
inbox claude -p work -n --no-shared
```

Put `--no-shared` before `--`. It also works for direct login and is not saved in the profile.
It skips shared-directory creation and does not set `INBOX_SHARED_DIR`.
Project and profile mounts may still expose the same host files.
`-n` only changes agent approval defaults; it does not disable sharing.

### Existing profiles and permissions

The shared mount hides an existing `<profile-directory>/shared` directory and prints a warning.
Its files remain on the host. Use `--no-shared` to see that profile-local directory again.
InBox does not merge or move its contents. A file or symbolic link at that path stops startup unless sharing is disabled.
The host `~/.inbox/shared` must also be a directory, not a file or symbolic link.

Host permissions still apply. InBox does not recursively change shared-file ownership or permissions.
Use updated InBox images; rebuild custom images from an updated base to preserve shared-file ownership during user-ID setup.
Creation and mount failures stop startup. Commas, double quotes, and control characters in the host shared path are unsupported.
Remote Docker needs the source on the daemon's host; Docker Desktop must permit access to it.
Direct image runs, including CI, need explicit mounts. See [CI usage](./running_in_ci.md).

[Documentation index](./README.md) · [Security model](./security.md)
