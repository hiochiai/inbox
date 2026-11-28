#!/bin/bash
set -euo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
source <(sed '$d' "$repo_dir/inbox")
INBOX_CONFIG_DIR="$test_dir/profiles"
DEFAULT_CONFIG_FILE="$INBOX_CONFIG_DIR/default.conf"
ENV_CONFIG_FILE="$INBOX_CONFIG_DIR/config.env"
INBOX_IMAGE="test/inbox:arguments"
mkdir -p "$test_dir/project with spaces"
cd "$test_dir/project with spaces"
touch glob-match.txt
SSH_AUTH_SOCK="$test_dir/ssh socket"
checks=0
forwarded=()

function docker() {
    if [[ $1 == info ]]; then echo fixture-daemon; return; fi
    printf '%s\0' "$@" > "$test_dir/actual"
    return "${docker_exit:-0}"
}

# Expected Docker arguments are specified independently of the launcher parser.
function check_run() {
    local agent="$1" profile="$2" defaults="$3" ssh="$4" socket="$5"
    shift 5
    local profile_dir="$agent"
    [[ -z "$profile" ]] || profile_dir="$agent-$profile"
    rm -f "$test_dir/actual"
    (main "$@") > "$test_dir/output" 2>&1
    local expected=(run -it --rm)
    if [[ "${expect_sign_in_with_chatgpt:-false}" == true ]]; then
        expected+=(-p 127.0.0.1:1455:61455 -e INBOX_SIGN_IN_WITH_CHATGPT=1)
    fi
    expected+=(-v "$INBOX_CONFIG_DIR/$profile_dir:/home/inbox"
        -v "$test_dir/project with spaces:/workspace"
        -e "HOST_UID=$(id -u)")
    if [[ "${expect_shared:-true}" == true ]]; then
        expected+=(--mount "type=bind,src=$INBOX_CONFIG_DIR/shared,dst=/home/inbox/shared"
            -e INBOX_SHARED_DIR=/home/inbox/shared)
    fi
    if [[ "$agent" != gemini ]]; then
        expected+=(-e INBOX_LAUNCH=parent)
        if [[ -n "$socket" ]]; then
            local dir key rows=''
            for dir in "$INBOX_CONFIG_DIR"/*; do
                key=${dir##*/}
                case "$key" in claude|claude-*|codex|codex-*|antigravity|antigravity-*) ;; *) continue ;; esac
                [[ -d "$dir" ]] || continue
                rows+="$key"$'\timage\t'"$INBOX_IMAGE"$'\t'"$(cd "$dir" && pwd -P)"$'\n'
            done
            expected+=(-e INBOX_ASK_DAEMON=fixture-daemon -e "INBOX_ASK_WORKSPACE=$(pwd -P)" -e "INBOX_ASK_PROFILES=${rows%$'\n'}")
        fi
    fi
    if [[ "$ssh" == true ]]; then
        expected+=(-v "$SSH_AUTH_SOCK:/run/ssh-agent" -e SSH_AUTH_SOCK=/run/ssh-agent)
    fi
    if [[ -n "$socket" ]]; then
        expected+=(-v "$socket:/var/run/docker.sock")
    fi
    for entry in ${expected_env[@]+"${expected_env[@]}"}; do
        expected+=(-e "$entry")
    done
    expected+=("$INBOX_IMAGE")
    if [[ "$defaults" == true ]]; then
        case "$agent" in
            claude|antigravity) expected+=(--dangerously-skip-permissions) ;;
            codex) expected+=(--dangerously-bypass-approvals-and-sandbox --no-daemon) ;;
            gemini) expected+=(--yolo) ;;
        esac
    fi
    if [[ ${#forwarded[@]} -gt 0 ]]; then
        expected+=("${forwarded[@]}")
    fi
    printf '%s\0' "${expected[@]}" > "$test_dir/expected"
    if ! cmp -s "$test_dir/expected" "$test_dir/actual"; then
        printf 'FAIL: Docker argv for %s\n' "$*" >&2
        exit 1
    fi
    checks=$((checks + 1))
}

function check_error() {
    local message="$1"
    shift
    rm -f "$test_dir/actual"
    local status=0
    (main "$@") > "$test_dir/error" 2>&1 || status=$?
    if [[ "$status" != 1 ]] || ! grep -q -- "$message" "$test_dir/error" || [[ -e "$test_dir/actual" ]]; then
        printf 'FAIL: expected parser error without Docker: %s\n' "$*" >&2
        cat "$test_dir/error" >&2
        exit 1
    fi
    checks=$((checks + 1))
}

for agent in antigravity claude codex gemini; do
    forwarded=()
    check_run "$agent" '' true false '' "$agent"
    check_run "$agent" '' false false '' "$agent" --
    forwarded=('')
    check_run "$agent" '' false false '' "$agent" -- ''
    forwarded=(--help --version 'hello world' '' '*.txt' $'line one\nline two' '"quoted"' '$(touch should-not-exist)' '`touch should-not-exist`' 'back\slash' '日本語')
    check_run "$agent" '' false false '' "$agent" -- "${forwarded[@]}"
    forwarded=(-p work --profile native -n --no-defaults -A --ssh-agent -D /agent/socket --docker-socket /other -- - --unknown --profile=agent)
    check_run "$agent" '' false false '' "$agent" -- "${forwarded[@]}"
    test ! -e should-not-exist

    forwarded=()
    check_run "$agent" work false true "$test_dir/docker socket" "$agent" -p work -A -D "$test_dir/docker socket" --
    check_run "$agent" work false true "$test_dir/docker socket" "$agent" --docker-socket "$test_dir/docker socket" --ssh-agent --profile work --
    check_run "$agent" last false true /last "$agent" -p first -D /first -A -A --profile last --docker-socket /last --
    forwarded=(mcp add --profile child -- -n --no-defaults '')
    check_run "$agent" work false false '' "$agent" -p work -- "${forwarded[@]}"

    # Unsupported flags, positional/empty arguments, and implicit forwarding fail.
    for bad in -n --no-defaults --help --version --unknown prompt '' - --profile=work -pwork -nA; do
        check_error 'Agent arguments must follow --' "$agent" "$bad"
    done
    check_error 'Agent arguments must follow --' "$agent" -p work prompt -- --help
    for option in -p --profile -D --docker-socket -e --env; do
        check_error 'Missing required argument' "$agent" "$option"
        check_error 'Missing required argument' "$agent" "$option" ''
        for next in -- -n --profile -; do
            check_error 'Expected a value' "$agent" "$option" "$next"
        done
    done

    # No socket means no SSH mount; retain the existing warning behavior.
    forwarded=()
    saved_socket="$SSH_AUTH_SOCK"
    SSH_AUTH_SOCK=''
    check_run "$agent" '' false false '' "$agent" -A --
    grep -q 'SSH_AUTH_SOCK is not set' "$test_dir/output"
    SSH_AUTH_SOCK="$saved_socket"
done

# Environment variables preserve values and the agent argument boundary.
export INBOX_TEST_EXPORTED='host value'
export INBOX_TEST_EMPTY=''
unset INBOX_TEST_MISSING
INBOX_TEST_LOCAL=local
for agent in antigravity claude codex gemini; do
    expected_env=('MODE=first' 'MODE=last' 'EMPTY=' 'EQUALS=a=b' 'DASH=-value' $'TEXT=hello world\n日本語\n' 'LITERAL=$(touch should-not-exist) *.txt' INBOX_TEST_EXPORTED INBOX_TEST_EMPTY)
    forwarded=(-e 'AGENT=value' --env '')
    check_run "$agent" work false false '' "$agent" -p work -e 'MODE=first' --env 'MODE=last' -e 'EMPTY=' -e 'EQUALS=a=b' -e 'DASH=-value' -e $'TEXT=hello world\n日本語\n' -e 'LITERAL=$(touch should-not-exist) *.txt' -e INBOX_TEST_EXPORTED --env INBOX_TEST_EMPTY -- "${forwarded[@]}"
    test ! -e should-not-exist
    expected_env=()
    check_error 'not set or exported' "$agent" -e INBOX_TEST_MISSING
    check_error 'not set or exported' "$agent" -e INBOX_TEST_LOCAL
    for spec in '=private-value' '1KEY=value' 'BAD-KEY=value'; do
        check_error 'Invalid environment variable name' "$agent" -e "$spec"
        ! grep -q private-value "$test_dir/error"
    done
    if [[ $agent != gemini ]]; then
        for spec in INBOX_LAUNCH INBOX_ASK_PROFILES INBOX_ASK_WORKSPACE INBOX_ASK_DAEMON; do
            check_error 'reserved' "$agent" -e "$spec"
        done
    fi
    for spec in HOST_UID HOST_UID=123 INBOX_SIGN_IN_WITH_CHATGPT=1 INBOX_SHARED_DIR INBOX_SHARED_DIR=/elsewhere; do
        check_error 'reserved by InBox' "$agent" -e "$spec"
    done
    check_error 'SSH_AUTH_SOCK cannot be set' "$agent" -A -e SSH_AUTH_SOCK=/tmp/socket
    check_error 'SSH_AUTH_SOCK cannot be set' "$agent" -e SSH_AUTH_SOCK=/tmp/socket -A
    expected_env=('SSH_AUTH_SOCK=/tmp/socket')
    forwarded=()
    check_run "$agent" '' true false '' "$agent" -e SSH_AUTH_SOCK=/tmp/socket
    expected_env=()
    check_error 'Agent arguments must follow --' "$agent" --env=KEY=value
    check_error 'Agent arguments must follow --' "$agent" -eKEY=value
done

# Sharing is independent of approval flags, agent arguments, and login actions.
forwarded=()
rmdir "$INBOX_CONFIG_DIR/shared"
expect_shared=false
for agent in antigravity claude codex gemini; do
    check_run "$agent" work false false '' "$agent" -p work --no-shared --no-shared --
    test ! -e "$INBOX_CONFIG_DIR/shared"
done
expect_sign_in_with_chatgpt=true
forwarded=(login)
check_run codex work false false '' codex -p work --no-shared --sign-in-with-chatgpt
test ! -e "$INBOX_CONFIG_DIR/shared"
expect_sign_in_with_chatgpt=false
expect_shared=true
forwarded=(--no-shared)
check_run claude '' false false '' claude -- --no-shared
test -d "$INBOX_CONFIG_DIR/shared"
forwarded=()

# Existing profile contents are preserved, and unsafe mount targets stop startup.
mkdir -p "$INBOX_CONFIG_DIR/claude-work/shared"
printf 'private\n' > "$INBOX_CONFIG_DIR/claude-work/shared/notes"
check_run claude work true false '' claude -p work
grep -q 'will be hidden' "$test_dir/output"
grep -q private "$INBOX_CONFIG_DIR/claude-work/shared/notes"
rm -r "$INBOX_CONFIG_DIR/claude-work/shared"
touch "$INBOX_CONFIG_DIR/claude-work/shared"
check_error 'must not be a file or symbolic link' claude -p work
expect_shared=false
check_run claude work true false '' claude -p work --no-shared
expect_shared=true
rm "$INBOX_CONFIG_DIR/claude-work/shared"
for target in "$INBOX_CONFIG_DIR/shared" "$test_dir/missing-target"; do
    ln -s "$target" "$INBOX_CONFIG_DIR/claude-work/shared"
    check_error 'must not be a file or symbolic link' claude -p work
    rm "$INBOX_CONFIG_DIR/claude-work/shared"
done

# Invalid source paths are never silently replaced; opt-out bypasses source checks.
rmdir "$INBOX_CONFIG_DIR/shared"
touch "$INBOX_CONFIG_DIR/shared"
check_error 'must be a directory' claude
expect_shared=false
check_run claude '' true false '' claude --no-shared
expect_shared=true
rm "$INBOX_CONFIG_DIR/shared"
ln -s "$test_dir/missing-shared" "$INBOX_CONFIG_DIR/shared"
check_error 'must be a directory' claude
rm "$INBOX_CONFIG_DIR/shared"

# A source creation failure must stop before Docker, including in conditional callers.
(
    function mkdir() {
        if [[ "${2:-}" == "$INBOX_CONFIG_DIR/shared" ]]; then return 1; fi
        command mkdir "$@"
    }
    check_error 'Cannot create shared directory' claude
)
checks=$((checks + 1))

# Read-only management operations and set-default must not create shared storage.
main --help > /dev/null
main version > /dev/null
main profile list > /dev/null
main profile default > /dev/null
main profile claude work > /dev/null
main profile set-default claude work > /dev/null
test ! -e "$INBOX_CONFIG_DIR/shared"
check_run claude work true false ''
test -d "$INBOX_CONFIG_DIR/shared"
rm "$ENV_CONFIG_FILE"

# Preserve spaces and shell metacharacters in the source as a single Docker argument.
(
    INBOX_CONFIG_DIR="$test_dir/child catalog"
    INBOX_IMAGE=registry/inbox
    mkdir -p "$INBOX_CONFIG_DIR"/{claude-work,codex,antigravity}
    INBOX_CONFIG_DIR=$(cd "$INBOX_CONFIG_DIR" && pwd -P)
    touch "$INBOX_CONFIG_DIR/claude-work/Dockerfile"
    bad="$test_dir/"$'trailing-newline\n'
    mkdir -p "$bad"; ln -s "$bad" "$INBOX_CONFIG_DIR/claude-invalid-target"
    actual=$(ask_profiles)
    expected=$(printf '%s\t%s\t%s\t%s\n' \
        antigravity image "registry/inbox:$INBOX_VERSION-antigravity" "$INBOX_CONFIG_DIR/antigravity" \
        claude-work custom registry/inbox:claude-work "$INBOX_CONFIG_DIR/claude-work" \
        codex image "registry/inbox:$INBOX_VERSION-codex" "$INBOX_CONFIG_DIR/codex")
    [[ "$actual" == "$expected" ]]
)
checks=$((checks + 1))
saved_config_dir="$INBOX_CONFIG_DIR"
INBOX_CONFIG_DIR="$test_dir/shared profiles with spaces"
check_run claude '' true false '' claude
test -d "$INBOX_CONFIG_DIR/shared"
INBOX_CONFIG_DIR="$test_dir/comma,profiles"
check_error 'absolute path without commas' claude
INBOX_CONFIG_DIR="$saved_config_dir"

expected_env=('LOGIN_TEST=value')
expect_sign_in_with_chatgpt=true
forwarded=(login)
check_run codex '' false false '' codex -e LOGIN_TEST=value --sign-in-with-chatgpt
expected_env=()
expect_sign_in_with_chatgpt=false

# Callback forwarding is opt-in and restricted to Codex.
expect_sign_in_with_chatgpt=true
forwarded=(login)
check_run codex work false false '' codex -p work --sign-in-with-chatgpt
forwarded=(login)
check_run codex '' false false '' codex --sign-in-with-chatgpt
check_run codex '' false false '' codex --sign-in-with-chatgpt --
expect_sign_in_with_chatgpt=false
check_error "cannot be combined" codex --sign-in-with-chatgpt -- login
check_error "cannot be combined" codex --sign-in-with-chatgpt -- --device-auth
check_error "cannot be combined" codex --sign-in-with-chatgpt -- ""
check_error "Agent arguments must follow --" codex --auth-callback
forwarded=(--sign-in-with-chatgpt)
check_run codex '' false false '' codex -- --sign-in-with-chatgpt
for agent in claude gemini antigravity; do
    check_error 'only supported for codex' "$agent" --sign-in-with-chatgpt
done

# Management commands do not become agent arguments.
rm -f "$test_dir/actual"
main --help > "$test_dir/help"
main -h > "$test_dir/short-help"
cmp "$test_dir/help" "$test_dir/short-help"
grep -q 'Agent arguments require this separator' "$test_dir/help"
main version > "$test_dir/version"
grep -q 'inbox version' "$test_dir/version"
main profile --help > "$test_dir/profile-help"
test ! -e "$test_dir/actual"
checks=$((checks + 4))
check_error 'Unknown command' -- --help
check_error 'Unknown command' unknown
check_error 'Agent arguments must follow --' claude --help
check_error 'Usage:'

# A checkout must support direct launcher execution.
"$repo_dir/inbox" version > "$test_dir/direct-version"
grep -q 'inbox version' "$test_dir/direct-version"
checks=$((checks + 1))

# Replacing defaults repairs invalid agents in either settings file.
for settings_file in "$ENV_CONFIG_FILE" "$DEFAULT_CONFIG_FILE"; do
    printf 'DEFAULT_AGENT=typo\nDEFAULT_PROFILE=old\n' > "$settings_file"
    check_error 'Invalid DEFAULT_AGENT' profile default
    main profile set-default claude work > /dev/null 2>&1
    main profile default > "$test_dir/repaired-default" 2>&1
    grep -q 'Default Agent: claude' "$test_dir/repaired-default"
    grep -q 'Default Profile: work' "$test_dir/repaired-default"
    rm -f "$ENV_CONFIG_FILE" "$DEFAULT_CONFIG_FILE"
    checks=$((checks + 2))
done

# Syntax errors must still prevent writes.
printf 'not an assignment\n' > "$ENV_CONFIG_FILE"
cp "$ENV_CONFIG_FILE" "$test_dir/config-before"
check_error 'Expected KEY=VALUE' profile set-default claude work
cmp "$ENV_CONFIG_FILE" "$test_dir/config-before"
rm "$ENV_CONFIG_FILE"
checks=$((checks + 1))

printf 'DEFAULT_AGENT=gemini\nDEFAULT_PROFILE=legacy\n' > "$DEFAULT_CONFIG_FILE"
main profile default > "$test_dir/default-legacy" 2>&1
grep -q 'Default Agent: gemini' "$test_dir/default-legacy"
grep -q 'Default Profile: legacy' "$test_dir/default-legacy"
grep -q 'deprecated' "$test_dir/default-legacy"
printf 'DEFAULT_AGENT=$(touch %s/legacy-executed)\nDEFAULT_PROFILE=legacy\n' "$test_dir" > "$DEFAULT_CONFIG_FILE"
check_error 'Invalid DEFAULT_AGENT' profile default
test ! -e "$test_dir/legacy-executed"
printf 'DEFAULT_AGENT=gemini\nDEFAULT_PROFILE=legacy\n' > "$DEFAULT_CONFIG_FILE"
main profile set-default claude work > /dev/null 2> "$test_dir/deprecation-warning"
grep -q 'DEFAULT_AGENT=claude' "$ENV_CONFIG_FILE"
grep -q "DEFAULT_PROFILE='work'" "$ENV_CONFIG_FILE"
test -f "$DEFAULT_CONFIG_FILE"
grep -q 'deprecated' "$test_dir/deprecation-warning"
main profile default > "$test_dir/default-new" 2>&1
grep -q 'Default Agent: claude' "$test_dir/default-new"
grep -q 'Default Profile: work' "$test_dir/default-new"
printf 'DEFAULT_AGENT=codex\n' > "$ENV_CONFIG_FILE"
main profile default > "$test_dir/default-partial" 2>&1
grep -q 'Default Agent: codex' "$test_dir/default-partial"
grep -q 'Default Profile: legacy' "$test_dir/default-partial"
forwarded=()
check_run claude legacy true false '' claude -p legacy
check_run claude '' true false '' claude

# Unrecognized configuration keys do not affect startup.
printf "UNRELATED_SETTING=value\n" > "$ENV_CONFIG_FILE"
rm "$DEFAULT_CONFIG_FILE"
forwarded=()
check_run claude "" true false "" claude
rm "$ENV_CONFIG_FILE"

# Defaults come from the user configuration, not host variables or project files.
export DEFAULT_AGENT=codex DEFAULT_PROFILE=other
printf "DEFAULT_AGENT=gemini\nDEFAULT_PROFILE=project\n" > .env
check_error "Usage:"
unset DEFAULT_AGENT DEFAULT_PROFILE
rm .env

# Literal defaults retain duplicate, quoting, CRLF, and no-final-newline behavior.
printf "DEFAULT_AGENT=bad\r\nDEFAULT_AGENT=codex\r\nDEFAULT_PROFILE=work" > "$ENV_CONFIG_FILE"
check_run codex work true false ""
printf "DEFAULT_AGENT=claude # first # second\nDEFAULT_PROFILE=work\n" > "$ENV_CONFIG_FILE"
check_run claude work true false ""
printf "DEFAULT_AGENT=\"claude\" # comment\nDEFAULT_PROFILE='work'\n" > "$ENV_CONFIG_FILE"
check_run claude work true false ""
printf 'DEFAULT_AGENT=$(touch should-not-exist)\n' > "$ENV_CONFIG_FILE"
check_error "Invalid DEFAULT_AGENT" claude
test ! -e should-not-exist
printf 'DEFAULT_PROFILE="unterminated\n' > "$ENV_CONFIG_FILE"
check_error "Invalid quoted value" claude
printf "not an assignment\n" > "$ENV_CONFIG_FILE"
check_error "Expected KEY=VALUE" claude
check_error "Expected KEY=VALUE" profile default
rm "$ENV_CONFIG_FILE"
check_run claude "" true false "" claude

# Preserve Docker/agent failure status through the actual launcher process.
mkdir -p "$test_dir/bin"
cat > "$test_dir/bin/docker" <<'DOCKER'
#!/bin/sh
exit 37
DOCKER
chmod +x "$test_dir/bin/docker"
# A malformed config must fail in the actual script, not just the sourced helpers.
mkdir -p "$test_dir/home/.inbox"
printf 'not an assignment\n' > "$test_dir/home/.inbox/config.env"
status=0
HOME="$test_dir/home" INBOX_IMAGE="$INBOX_IMAGE" PATH="$test_dir/bin:$PATH" \
    bash "$repo_dir/inbox" claude > "$test_dir/config-error" 2>&1 || status=$?
test "$status" = 1
grep -q 'Expected KEY=VALUE' "$test_dir/config-error"
checks=$((checks + 1))
status=0
# A separate process avoids conditional-function errexit behavior masking failures.
INBOX_IMAGE="$INBOX_IMAGE" PATH="$test_dir/bin:$PATH" bash -c '
    source <(sed '\''$d'\'' "$1/inbox")
    INBOX_CONFIG_DIR="$2/profiles"
    DEFAULT_CONFIG_FILE="$INBOX_CONFIG_DIR/default.conf"
    ENV_CONFIG_FILE="$INBOX_CONFIG_DIR/config.env"
    main claude -- --version
' test "$repo_dir" "$test_dir" > /dev/null 2>&1 || status=$?
test "$status" = 37
checks=$((checks + 1))
printf 'PASS: %s checks (all agents, exact Docker argv, parser errors, management commands, exit status)\n' "$checks"
