#!/bin/bash
# Run on the Docker host with a locally built Codex image.
set -euo pipefail
base=${1:?Usage: bash tests/inbox_ask_docker.sh <built-codex-image>}
repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
tag="inbox-ask-fixture:${tmp##*.}"
cleanup() {
    docker image rm "$tag" >/dev/null 2>&1 || :
    rm -rf -- "$tmp"
}
trap cleanup EXIT
# shellcheck source=inbox
source <(sed '$d' "$repo/inbox")
INBOX_CONFIG_DIR="$tmp/profiles"
DEFAULT_CONFIG_FILE="$INBOX_CONFIG_DIR/default.conf"
ENV_CONFIG_FILE="$INBOX_CONFIG_DIR/config.env"
INBOX_IMAGE=$tag
project="$tmp/project with space, and \"quotes\""
mkdir -p "$INBOX_CONFIG_DIR"/{codex/shared,codex-reviewer,claude} "$project/sub dir" "$tmp/build"
chmod -R a+rwx "$tmp"
printf 'original\n' > "$project/marker"
cat > "$tmp/build/codex" <<'STUB'
#!/bin/bash
set -eu
[[ $* == '--no-daemon -a never exec --sandbox danger-full-access --skip-git-repo-check -' ]]
test "$(pwd)" = '/workspace/sub dir'
test "$(cat ../marker)" = original
test ! -S /var/run/docker.sock
test ! -e /run/ssh-agent
test -z "${INBOX_SHARED_DIR:-}${PARENT_ONLY:-}"
if (echo changed > ../marker) 2>/dev/null; then exit 92; fi
touch "$HOME/used"
[[ -z ${INBOX_ASK_PROFILES:-} ]]
inbox-ask --help | grep -q 'Project: read-only'
IFS= read -r action
case "$action" in
    fail) echo 'fixture failure'; exit 37 ;;
    wait) touch "$HOME/waiting"; sleep 60 ;;
    *) printf '%s\n' "$action"; cat ;;
esac
STUB
chmod +x "$tmp/build/codex"
printf 'FROM %s\nRUN rm /usr/local/bin/codex\nCOPY codex /usr/local/bin/codex\n' "$base" > "$tmp/build/Dockerfile"
command docker build -q -t "$tag" "$tmp/build" >/dev/null
socket=${INBOX_TEST_SOCKET:-/var/run/docker.sock}
function docker() {
    if [[ $1 == run && $2 == -it ]]; then
        shift 2
        command docker run -i "$@"
    else
        command docker "$@"
    fi
}
cd "$project"
main codex -D "$socket" -e CI=1 -e PARENT_ONLY=secret -- bash -eu -c '
    cd "/workspace/sub dir"
    inbox-ask --help | grep -q "Shared mount: on. Docker socket: requested"
    printf "%s\n" "-begin" "second line" | inbox-ask codex -p reviewer > /tmp/answer
    printf "%s\n" "-begin" "second line" | cmp - /tmp/answer
    if inbox-ask codex -p unknown </dev/null > /tmp/out 2>/tmp/err; then exit 1; fi
    grep -q "Unknown child profile" /tmp/err
    if inbox-ask codex </dev/null > /tmp/out 2>/tmp/err; then exit 1; fi
    grep -q "empty" /tmp/err
    if inbox-ask codex -p ../bad </dev/null > /tmp/out 2>/tmp/err; then exit 1; fi
    grep -q "profile name" /tmp/err
    if INBOX_ASK_DAEMON=elsewhere inbox-ask codex <<< "test" 2>/tmp/err; then exit 1; fi
    grep -q "does not match" /tmp/err
    if inbox-ask claude <<< test 2>/tmp/err; then exit 1; fi
    grep -q "does not support inbox-ask" /tmp/err
    status=0; inbox-ask codex <<< fail > /tmp/out 2>/tmp/err || status=$?
    test "$status" = 37
    test ! -s /tmp/out
    grep -q "fixture failure" /tmp/err
    inbox-ask codex <<< wait >/tmp/cancel 2>&1 &
    running=$!
    for ((i=0; i<150; i++)); do [[ ! -e "$HOME/waiting" ]] || break; sleep 0.1; done
    test -e "$HOME/waiting"
    [[ $(inbox-ask codex -p reviewer <<< parallel) == parallel ]]
    kill -TERM "$running"
    status=0; wait "$running" || status=$?; test "$status" = 143
    [[ $(inbox-ask codex -p reviewer <<< after) == after ]]
'
test -e "$INBOX_CONFIG_DIR/codex-reviewer/used"
test "$(cat marker)" = original
test -z "$(command docker ps -aq --filter ancestor="$tag")"
main codex --no-shared -e CI=1 -- bash -eu -c '
    inbox-ask --help | grep -q "Shared mount: off. Docker socket: not requested"
    if inbox-ask codex <<< test 2>/tmp/err; then exit 1; fi
    grep -q "Start the parent" /tmp/err
'
printf 'PASS: launcher, child mounts and input, profile selection, errors, cancellation and no-Docker help\n'
