#!/bin/bash

# Get host user UID from environment variable
HOST_UID=${HOST_UID:-1000}

# Give inbox user password-less sudo access to apt
echo "inbox ALL=(ALL) NOPASSWD: /usr/bin/apt, /usr/bin/apt-get" > /etc/sudoers.d/inbox-apt
chmod 440 /etc/sudoers.d/inbox-apt

# Match the host UID without recursively changing ownership under mounted HOME.
if [[ "$(id -u inbox)" != "$HOST_UID" ]]; then
    original_home=$(getent passwd inbox | cut -d: -f6)
    [[ -n "$original_home" ]] || { echo "Error: Cannot find the inbox home directory." >&2; exit 1; }
    temporary_home=$(mktemp -d /tmp/inbox-user.XXXXXXXX) || exit 1
    uid_status=0
    usermod -d "$temporary_home" -u "$HOST_UID" inbox || uid_status=$?
    # Restore HOME even if the UID update failed. Never move mounted files.
    if ! usermod -d "$original_home" inbox; then
        echo "Error: Cannot restore the inbox home directory." >&2
        exit 1
    fi
    rmdir "$temporary_home" || exit 1
    if [[ "$uid_status" != 0 ]]; then
        echo "Error: Cannot match inbox UID to HOST_UID=$HOST_UID." >&2
        exit "$uid_status"
    fi
fi

# Fix ownership of SSH_AUTH_SOCK
if [[ -n "${SSH_AUTH_SOCK:-}" ]]; then
	chown inbox:inbox "${SSH_AUTH_SOCK}" 2>/dev/null || true
fi

# Fix permissions for Docker socket (DooD)
if [[ -S "/var/run/docker.sock" ]]; then
    socket_gid=$(stat -Lc '%g' /var/run/docker.sock) || exit 1
    if ! getent group "$socket_gid" >/dev/null; then
        groupadd -g "$socket_gid" "inbox-docker-$socket_gid" || exit 1
    fi
    usermod -aG "$socket_gid" inbox || exit 1
fi

gosu inbox sh -c '
    dir="$HOME/.gemini/config/skills"
    link="$dir/inbox-runtime"
    if [ ! -e "$link" ] && [ ! -L "$link" ]; then
        mkdir -p "$dir" && ln -sT /usr/local/share/inbox/skills/inbox-runtime "$link" ||
            { [ -e "$link" ] || [ -L "$link" ] || echo "Warning: Cannot register the InBox runtime skill." >&2; }
    fi
'

if [[ "${INBOX_LAUNCH:-}" == child ]]; then
    exec gosu inbox /usr/local/lib/inbox/ask-child antigravity
fi

# In CI (e.g. GitLab Runner docker executor), the runner passes its job shell
# as the command. Run it as the inbox user instead of forcing the agent binary,
# so the job script can invoke the agent itself after the setup above.
if [[ -n "${CI:-}" ]] && command -v "${1:-}" >/dev/null 2>&1; then
	exec gosu inbox "$@"
fi

# Execute the command as the inbox user
exec gosu inbox agy "$@"
