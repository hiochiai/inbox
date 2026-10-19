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
It leaves configured additional mounts unchanged. Other mounts may still expose the same host files.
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

### Additional configured mounts

Add bind mounts to `~/.inbox/config.env`. They apply to every agent and profile, including saved-default startup and direct login.

Create the file if needed, then edit it without replacing existing settings:

```bash
mkdir -p "$HOME/.inbox"
touch "$HOME/.inbox/config.env"
${EDITOR:-vi} "$HOME/.inbox/config.env"
```

For example, merge these entries using existing absolute host paths:

```bash
INBOX_BIND_MOUNT_reference='/srv/agent reference:/shared/reference:ro'
INBOX_BIND_MOUNT_cache='/srv/agent-cache:/shared/cache:rw'
```

Start any agent as usual:

```bash
inbox claude -p work -n
```

All agents can read these directories. A `rw` mount also lets them modify the host files and each other's shared data.
Use `ro` for reference material. File permissions still apply; InBox does not change ownership of shared directories.

### Keys and values

Use `INBOX_BIND_MOUNT_<name>=/absolute/source:/absolute/target[:ro|rw]`.
The name is any nonempty combination of ASCII letters, digits, and underscores; it need not be a number.
Names are case-sensitive. Repeating a key replaces its value; **the last definition wins**.
Only the final mount value is validated, but every assignment must have valid syntax.
Different keys create separate mounts, in first-key appearance order.

The mode defaults to `rw`. Only bind mounts are supported; named Docker volumes are not accepted.
Remove a key to remove its mount. An empty mount value is an error.

The parser accepts blank lines, `#` comments, single-quoted or double-quoted values, CRLF, and files without a final newline.
Write `KEY=VALUE` without spaces around `=`. Inline comments follow a closing quote or whitespace after an unquoted value.
Quote paths containing spaces or `#`.
Values are literal: shell commands, variable expansion, escape sequences, and multiline values are not evaluated.
Write absolute paths rather than `$HOME` or `~`. `export KEY=VALUE` is not supported.

Colons delimit the mount fields and cannot appear inside paths.
Commas, double quotes, and control characters in paths are unsupported.
Container targets must not contain `.` / `..` components, repeated slashes, or a trailing slash.

### Conflicts and errors

The following targets, their parents, and their children are reserved:

- `/workspace`
- `/home/inbox`
- `/run/ssh-agent`
- `/var/run/docker.sock`

Additional targets must not overlap each other. Use a separate location such as `/shared/reference`.
An invalid configuration stops agent startup before Docker is called.
Help, version, update, and profile listing remain available without parsing the settings file.
Default inspection, profile path lookup, and `set-default` also validate the configuration syntax and shared mounts.

For additional configured mounts, InBox uses Docker's `--mount type=bind` without creating the source.
A missing source produces a Docker error. The default shared directory is created automatically.
Source paths belong to the Docker daemon's host; remote Docker and Docker Desktop may require additional setup.

### Configuration scope

Only `~/.inbox/config.env` supplies additional configured mounts. Project `.env` files and similarly named host environment variables are not read.
The default shared mount does not require a configuration entry.
The file is not forwarded into the container as environment variables.
Other well-formed keys are ignored for now.
`-n` controls agent approval defaults and does not disable mounts.

`DEFAULT_AGENT` and `DEFAULT_PROFILE` also belong in `~/.inbox/config.env`.
`inbox profile set-default` appends their new values while preserving existing mount settings.
The old `~/.inbox/default.conf` is deprecated and remains a fallback for either key missing from `config.env`.
InBox reads its simple assignments as literal data, prints a migration warning, and never executes it as shell code.
For example, `DEFAULT_AGENT=claude` and `DEFAULT_PROFILE=work` select the usual startup profile.
See [default startup](./default_startup.md) for migration and empty-value behavior.

[Documentation index](./README.md) · [Security model](./security.md)
