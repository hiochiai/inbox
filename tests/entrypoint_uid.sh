#!/bin/bash
# Exercise UID setup and its error paths without touching the system account database.
set -euo pipefail
repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
checks=0
for agent in claude codex antigravity gemini; do
    sed -n '/^# Match the host UID/,/^# Fix ownership/{ /^# Fix ownership/!p; }' \
        "$repo_dir/boxes/$agent/entrypoint.sh" > "$test_dir/setup"
    for scenario in unchanged success uid_failure restore_failure; do
        status=0
        (
            HOST_UID=23456
            function id() {
                if [[ "$scenario" == unchanged ]]; then printf '23456\n'; else printf '1000\n'; fi
            }
            function getent() { printf 'inbox:x:1000:1000::/home/inbox:/bin/bash\n'; }
            function mktemp() { command mktemp -d "$test_dir/home.XXXXXXXX"; }
            function usermod() {
                printf '%s\n' "$*" >> "$test_dir/calls"
                if [[ "$*" == *'-u '* ]]; then
                    test "$1" = -d && test "$2" != /home/inbox && test -d "$2" || exit 90
                    [[ "$scenario" != uid_failure ]] || return 12
                elif [[ "$scenario" == restore_failure ]]; then
                    return 13
                fi
            }
            source "$test_dir/setup"
        ) > "$test_dir/output" 2>&1 || status=$?
        case "$scenario" in
            unchanged) test "$status" = 0; test ! -e "$test_dir/calls" ;;
            success) test "$status" = 0; grep -q -- '-d /home/inbox inbox' "$test_dir/calls" ;;
            uid_failure) test "$status" = 12; grep -q -- '-d /home/inbox inbox' "$test_dir/calls" ;;
            restore_failure) test "$status" = 1; grep -q 'Cannot restore' "$test_dir/output" ;;
        esac
        rm -f "$test_dir/calls"
        checks=$((checks + 1))
    done
done
printf 'PASS: %s entrypoint UID setup checks\n' "$checks"
