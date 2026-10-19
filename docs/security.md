## Security model

InBox runs agents in Docker containers. Agents can edit your project and read the selected profile.
InBox does not provide a hardened sandbox, a network policy, or encrypted credential storage.

### What is separated

By default, InBox mounts the selected profile, current project, and `~/.inbox/shared`.
Files inside these directories are accessible to the agent.
Configured [shared bind mounts](./shared_mounts.md) expose additional host paths to every agent and profile.
Their `rw` mode permits changes shared across sessions; `ro` still permits reading the contents.
Starting InBox from your home directory therefore exposes everything under that directory.

The [default shared directory](./shared_mounts.md) exposes `~/.inbox/shared` read-write at `/home/inbox/shared`.
Work and personal profiles share these files by default.
Agents can read, change, or delete other sessions' shared data, which persists after container exit.
Keep credentials and profile-private data outside this directory. Concurrent writers must coordinate their own updates.
The `--no-shared` option omits this mount only; `-n` does not disable it.
Other mounts can still expose the same files. Neither option creates a security boundary.

Docker isolation depends on your Docker setup and operating system. It does not guarantee protection against container escapes.
The container is removed at exit; files in the project, profile, and shared directory remain.

### What is exposed

| Resource | Access |
| --- | --- |
| Project at `/workspace` | Read and write, including `.git` and any project secrets |
| Profile at `/home/inbox` | Read and write, including credentials and saved settings |
| Shared directory at `/home/inbox/shared` | Read and write across all agents and profiles; omitted with `--no-shared` |
| Network | Normal Docker networking; InBox does not filter outgoing data |
| Approval prompts | InBox adds flags that skip prompts unless you use `-n` |
| Container user | Startup begins as root, attempts user-ID setup, then runs as `inbox`. Package-manager sudo is allowed. |

See the [CLI reference](./cli_reference.md#launch-an-agent) for each agent's default flag.
Direct ChatGPT login omits these flags automatically.

`-n` only omits InBox's default flag. The agent's settings still control approvals and its own sandbox.
InBox adds no capability restrictions, read-only root filesystem, resource limits, or restricted network.

An agent can read credentials in its profile. Profiles organize accounts; they do not isolate users who distrust each other.
Use trusted images and profile files. The launcher parses `config.env` and deprecated `default.conf` as literal data; it does not execute either file.

### Optional host connections

| Connection | Additional access |
| --- | --- |
| `-D <socket>` | Host Docker control. An agent can start containers that mount other host paths. |
| `-A` | Use of loaded SSH keys through the SSH agent. Key files are not copied. |
| Custom images and MCP servers | Code you choose can use the project, profile, and enabled connections. |

A Docker daemon running as root can give a socket-connected agent root access to the host.
Remote and rootless Docker have different access limits.

SSH forwarding lets container processes request signatures and authenticate with loaded keys.
The entrypoint tries to change socket ownership. Socket behavior varies by host and Docker installation.

Custom image builds use the profile directory as their build context.
Use a [`.dockerignore`](./custom_images.md#prepare-and-build) to exclude credentials before building.

For experiments, use a separate project copy and profile. InBox does not create project copies automatically.
Also use `--no-shared` and review additional mounts to avoid changing shared data.
A Git worktree may share Git metadata; it is not a security boundary.

### Local-first does not mean offline

InBox adds no hosted service or account. Agents and tools can send data to their providers and configured services.
Those services' policies and account permissions still apply.

[Documentation index](./README.md) · [CLI reference](./cli_reference.md)
