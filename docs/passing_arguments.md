## Pass arguments to an agent

Put InBox options before `--`. Put the agent's options and prompt after it.
These examples require InBox v0.15.0 or newer.

Run this in your host terminal to show Claude's help:

```bash
inbox claude -p work -- --help
```

For a prompt, use Claude's own `-p` option after the separator:

```bash
inbox claude -p work -- -p "Explain this project"
```

The first `-p work` selects the InBox profile. The second `-p` sends a prompt to Claude.
Adding `--` omits InBox's default approval-skipping flag; pass `--dangerously-skip-permissions` after `--` if you still want it.
The prompt requires a logged-in profile and provider access.

To set container variables, use `-e KEY=VALUE` or forward exported host variables with `-e KEY` before `--`.
See [environment variable options](./cli_reference.md#pass-environment-variables) for details.

See the [CLI reference](./cli_reference.md#launch-an-agent) for all argument rules and [migration examples](./cli_reference.md#argument-migration).
For jobs without a terminal, use [images directly in CI](./running_in_ci.md).

[Documentation index](./README.md) · [Manage profiles](./profiles.md)

Agent examples: [Claude](./claude/passing_arguments.md), [Codex](./codex/passing_arguments.md), [Antigravity](./antigravity/passing_arguments.md), [Gemini](./gemini/passing_arguments.md).
