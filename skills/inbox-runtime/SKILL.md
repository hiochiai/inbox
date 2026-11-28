---
name: inbox-runtime
description: Use when asked to have another agent (Claude Code, Codex or Antigravity) review or investigate work, or to choose where to save a file based on who needs to see it, where it can be written, or how long it should persist.
---

Run `inbox-ask --help` to see this session's project, profile, shared mount and Docker socket settings. If the helper is missing or the settings are unknown, inspect `/proc/self/mountinfo` before choosing a persistent location. Direct Docker and CI launches use their own mounts.

## Choose where to save a file

| Location | Lifetime and access in a normal InBox session |
|---|---|
| `/workspace` | Files saved in the host project are visible to the person running InBox. A child sees the same project and its submounts read-only. |
| `$HOME` (`/home/inbox`) | Settings and working files persist across sessions using this profile. Both parents and children can write to their own profiles. |
| `$HOME/shared` | With the shared mount on, all profiles using it can access these files. With `--no-shared` or in a child, this path belongs to the individual profile. |
| `/tmp` and other unmounted directories | Changes disappear when Docker removes the container. Include tools needed in future sessions in a custom image. |

Choose a writable location with the requested lifetime and audience. If none fits, explain which location is missing. When you save the file, report its path and who can access it.

## Ask another agent

Use the requested agent and, when specified, its profile. Send the task and relevant conversation context on stdin. Each call starts one child and returns its answer on stdout.

```bash
printf '%s\n' 'Review the current changes and report any regressions.' | inbox-ask codex -p reviewer
```

The host user signs in to the child's profile and starts the parent from the project with `-D <docker-socket>`. Use a local Docker daemon that can mount the host project and profile paths. The socket gives the parent control of that daemon.

The child has network access. InBox mounts only the project and the child's writable profile. Choose a project containing only files the child should read. For example, mounting the host user's entire home can expose other profiles, shared files and sockets. If the project overlaps the child's profile, the child can change those files through its profile path.

A child can read project files with or without Git and return findings or a proposed change. Git operations in a linked worktree require its Git directory inside the project mount. Apply requested edits in the writable parent project. If a child cannot run, report the reason from the helper. If an older custom image lacks the helper, update its base and rebuild it on the host.
