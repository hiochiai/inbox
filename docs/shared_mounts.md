## Share directories across agents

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
Only the final value is validated. Different keys create separate mounts, in first-key appearance order.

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
Help and profile management remain available.

InBox uses Docker's `--mount type=bind`, so a missing source produces a Docker error instead of creating a directory.
Source paths belong to the Docker daemon's host; remote Docker and Docker Desktop may require additional setup.

### Configuration scope

Only `~/.inbox/config.env` supplies these mounts. Project `.env` files and similarly named host environment variables are not read.
The file is not forwarded into the container as environment variables.
Other well-formed keys are ignored for now.
`-n` controls agent approval defaults and does not disable mounts.

`DEFAULT_AGENT` and `DEFAULT_PROFILE` still live in `~/.inbox/default.conf`.
Their migration will be a separate change. `inbox profile set-default` continues to update only that file.

[Documentation index](./README.md) · [Security model](./security.md)
