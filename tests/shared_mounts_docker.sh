#!/bin/bash
# Run against a freshly built InBox image. Uses only disposable test data.
set -euo pipefail
image="${1:?Usage: bash tests/shared_mounts_docker.sh <image> [platform]}"
platform_args=()
[[ -z "${2:-}" ]] || platform_args=(--platform "$2")

# Exercise socket access without exposing the host Docker daemon.
docker run --rm ${platform_args[@]+"${platform_args[@]}"} --network none -e CI=true \
    --entrypoint bash "$image" -ec '
        socket=/var/run/docker.sock
        gid=23459
        while getent group "$gid" >/dev/null; do ((gid+=1)); done
        ssh-agent -a "$socket" >/dev/null
        chown "0:$gid" "$socket"
        chmod 660 "$socket"
        /usr/local/bin/entrypoint.sh test -w "$socket"
        test "$(stat -c %u:%g:%a "$socket")" = "0:$gid:660"
    '

test_dir=$(mktemp -d)
reader_id=''
function cleanup() {
    [[ -z "$reader_id" ]] || docker rm -f "$reader_id" >/dev/null 2>&1 || true
    docker run --rm ${platform_args[@]+"${platform_args[@]}"} --entrypoint bash \
        --mount "type=bind,src=$test_dir,dst=/test" "$image" \
        -c 'chmod -R u+rwX /test; chown -R "$1" /test' test "$(id -u):$(id -g)" >/dev/null 2>&1 || true
    rm -rf "$test_dir"
}
trap cleanup EXIT
mkdir -p "$test_dir/profile-a/shared" "$test_dir/profile-b" "$test_dir/shared"
printf 'private\n' > "$test_dir/profile-a/shared/private"
touch "$test_dir/shared/old-owner" "$test_dir/shared/new-owner" "$test_dir/shared/other-owner"

# Force a UID transition and exercise the old recursive-chown trigger condition.
old_uid=$(docker run --rm ${platform_args[@]+"${platform_args[@]}"} --entrypoint id "$image" -u inbox)
test_uid=23456
[[ "$old_uid" != "$test_uid" ]] || test_uid=23457
docker run --rm ${platform_args[@]+"${platform_args[@]}"} --entrypoint bash \
    --mount "type=bind,src=$test_dir,dst=/test" "$image" -c '
        chown "$1" /test/profile-a /test/profile-b /test/shared /test/shared/old-owner
        chown "$2" /test/shared/new-owner
        chown 23458 /test/shared/other-owner
        chmod 777 /test/shared
    ' test "$old_uid" "$test_uid"

# A running reader must see files created later by another profile.
reader_id=$(docker run -d ${platform_args[@]+"${platform_args[@]}"} \
    -e CI=true -e "HOST_UID=$test_uid" -e INBOX_SHARED_DIR=/home/inbox/shared \
    --mount "type=bind,src=$test_dir/profile-a,dst=/home/inbox" \
    --mount "type=bind,src=$test_dir/shared,dst=/home/inbox/shared" "$image" \
    bash -ec 'test "$(id -u)" = "$1"; test "$(getent passwd inbox | cut -d: -f6)" = /home/inbox; test ! -e "$INBOX_SHARED_DIR/private"; touch "$INBOX_SHARED_DIR/.reader-ready"; exec sleep 120' test "$test_uid")
docker exec "$reader_id" bash -ec '
    for attempt in {1..100}; do
        [[ ! -e /home/inbox/shared/.reader-ready ]] || exit 0
        sleep 0.1
    done
    echo "Reader entrypoint did not become ready." >&2
    exit 1
'
docker run --rm ${platform_args[@]+"${platform_args[@]}"} \
    -e CI=true -e "HOST_UID=$test_uid" -e INBOX_SHARED_DIR=/home/inbox/shared \
    --mount "type=bind,src=$test_dir/profile-b,dst=/home/inbox" \
    --mount "type=bind,src=$test_dir/shared,dst=/home/inbox/shared" "$image" \
    bash -ec 'mkdir "$INBOX_SHARED_DIR/results"; printf shared > "$INBOX_SHARED_DIR/results/.note"'
docker exec --user "$test_uid" "$reader_id" bash -ec \
    'test "$(cat /home/inbox/shared/results/.note)" = shared'
docker rm -f "$reader_id" >/dev/null
reader_id=''

# Container removal must preserve data and every original file owner.
test "$(cat "$test_dir/shared/results/.note")" = shared
test "$(cat "$test_dir/profile-a/shared/private")" = private
test "$(stat -c %u "$test_dir/shared/old-owner")" = "$old_uid"
test "$(stat -c %u "$test_dir/shared/new-owner")" = "$test_uid"
test "$(stat -c %u "$test_dir/shared/other-owner")" = 23458
printf 'PASS: shared mount persistence, live visibility, profile hiding, and ownership (%s)\n' "$image"
