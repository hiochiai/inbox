## Set default startup

Choose the agent and profile that `inbox` starts with no arguments.
Run these commands in your host terminal after installing InBox.
`inbox profile set-default` saves the selection in `~/.inbox/config.env`.

1. Save your selection:

   ```bash
   inbox profile set-default claude work
   ```

2. Check it:

   ```bash
   inbox profile default
   ```

   Expected output:

   ```text
   Default Agent: claude
   Default Profile: work
   ```

3. From your project directory, start the saved selection:

   ```bash
   inbox
   ```

This uses InBox's default flags that skip agent approvals. To omit them, run `inbox claude -p work --` instead.
Starting `inbox` with no arguments does not enable SSH or Docker socket access.

Setting a default does not create a profile directory. The first launch creates it.
The unnamed profile is a separate choice; see [profile selection rules](./cli_reference.md#manage-profiles-and-the-launcher).

`~/.inbox/default.conf` is deprecated. Each key missing from `config.env` falls back to its legacy value.
An explicitly empty value in `config.env` overrides the legacy value too.
Running `inbox profile set-default` writes both keys to `config.env` and leaves `default.conf` in place.
Settings-loading commands keep printing a migration warning while the old file exists, even after migration.

Migrate by running `inbox profile set-default claude work`, using your agent and profile, or editing `config.env` directly.
After checking the saved selection, remove the deprecated file to stop the warning.
Legacy assignments must follow the [literal configuration format](#configuration-format); shell expressions are not evaluated.

`set-default` can replace an invalid saved agent name. Syntax errors must be fixed first.
Profile names saved by this command cannot contain single quotes or line breaks.

### Configuration format

`~/.inbox/config.env` accepts `DEFAULT_AGENT` and `DEFAULT_PROFILE` as literal `KEY=VALUE` assignments.
Project `.env` files and similarly named host environment variables do not supply these settings.
InBox does not forward the configuration file as container environment variables.

Blank lines, `#` comments, quoted values, CRLF, and a missing final newline are supported.
Use no spaces around `=`. Inline comments follow a closing quote or whitespace after an unquoted value.
Quote values containing spaces or `#`. Repeated keys use the last value; every assignment must have valid syntax.
Shell commands, variable expansion, escapes, and multiline values are not evaluated. `export KEY=VALUE` is unsupported.
Other well-formed keys are ignored.

[Documentation index](./README.md) · [Manage profiles](./profiles.md)

Agent examples: [Claude](./claude/setting_default_profile.md), [Codex](./codex/setting_default_profile.md), [Antigravity](./antigravity/setting_default_profile.md), [Gemini](./gemini/setting_default_profile.md).
