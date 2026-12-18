#!/usr/bin/env bash
# Copyright 2026 Ronny Trommer <ronny@no42.org>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Tests scripts/smoke.sh with small stacks.
#
# ENGINE: docker or podman, default docker
set -euo pipefail

export ENGINE="${ENGINE:-docker}"
case "$ENGINE" in
  docker) compose=(docker compose) app=/stack-play-smoke-app-1 ;;
  podman) compose=(podman-compose) app="stack-play-smoke_app_1" ;;
esac

smoke="$(cd "$(dirname "$0")/.." && pwd)/scripts/smoke.sh"
project=com.docker.compose.project
work="$(mktemp -d)"
bystander="$work/bystander-$$"
export SETTLE_SECONDS=10

cleanup() {
  [ ! -f "$bystander/compose.yml" ] || "${compose[@]}" -f "$bystander/compose.yml" down -v -t 0 2> /dev/null
  rm -rf "$work"
}
trap cleanup EXIT

failed=0
fail() {
  echo "FAILED: $1"
  failed=1
}

# expect <case> <exit code> <stack-dir> [<text in the output>]
expect() {
  local actual=0
  "$smoke" "$3" > "$work/log" 2>&1 || actual=$?
  if [ "$actual" -ne "$2" ]; then
    fail "$1: expected exit code $2, got $actual"
    cat "$work/log"
  fi
  if ! grep -qF -- "${4:-}" "$work/log"; then
    fail "$1: output does not contain '$4'"
  fi
  if [ -n "$("$ENGINE" ps -aq --filter "label=$project=stack-play-smoke")" ]; then
    fail "$1: containers left behind"
  fi
  if [ -n "$("$ENGINE" volume ls -q --filter "label=$project=stack-play-smoke")" ]; then
    fail "$1: volumes left behind"
  fi
}

# Creates the stack <name> from the Compose file on stdin
stack() {
  mkdir -p "$work/$1"
  cat > "$work/$1/compose.yml"
}

stack "bystander-$$" <<'YML'
volumes:
  data: {}
services:
  app:
    image: docker.io/alpine:3.25.1
    init: true
    command: ["sleep", "300"]
    volumes:
      - data:/data
YML
"${compose[@]}" -f "$bystander/compose.yml" up -d 2> /dev/null

expect healthy 0 "$bystander"

# The same stack under its default project name must survive the smoke test
name="$(basename "$bystander")"
[ -n "$("$ENGINE" ps -q --filter "label=$project=$name")" ] || fail "bystander: container is gone"
[ -n "$("$ENGINE" volume ls -q --filter "label=$project=$name")" ] || fail "bystander: volume is gone"

stack one-shot <<'YML'
services:
  setup:
    image: docker.io/alpine:3.25.1
    command: ["true"]
  app:
    image: docker.io/alpine:3.25.1
    init: true
    command: ["sleep", "300"]
    depends_on:
      setup:
        condition: service_completed_successfully
YML
expect one-shot 0 "$work/one-shot"

stack late-crash <<'YML'
services:
  app:
    image: docker.io/alpine:3.25.1
    command: ["sh", "-c", "sleep 5; exit 1"]
YML
expect "late crash" 1 "$work/late-crash" "crashed containers: $app"

stack crash-loop <<'YML'
services:
  app:
    image: docker.io/alpine:3.25.1
    restart: always
    command: ["sh", "-c", "sleep 5; exit 1"]
YML
expect "crash loop" 1 "$work/crash-loop" "crashed containers: $app"

stack unhealthy <<'YML'
services:
  app:
    image: docker.io/alpine:3.25.1
    init: true
    command: ["sleep", "300"]
    healthcheck:
      test: ["CMD", "sh", "-c", "echo broker not reachable; exit 1"]
      interval: 2s
      retries: 2
YML
expect unhealthy 1 "$work/unhealthy" "broker not reachable"

stack bad-tag <<'YML'
services:
  app:
    image: docker.io/alpine:does-not-exist
YML
expect "bad tag" 1 "$work/bad-tag" "the stack did not become healthy"

exit "$failed"
