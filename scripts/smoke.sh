#!/usr/bin/env bash
# Copyright 2026 Ronny Trommer <ronny@no42.org>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Starts one stack, checks that it stays up, and removes it with its volumes.
# Exits with 0 if the stack is healthy and 1 if not.
#
# Usage: smoke.sh <stack-dir>
# SETTLE_SECONDS: time between "healthy" and the second look, default 30
set -euo pipefail

stack="${1:?usage: smoke.sh <stack-dir>}"

# The default project name is the directory name, which can belong to a stack the user
# is running. The cleanup would then delete its volumes.
compose() {
  docker compose -p stack-play-smoke -f "$stack/compose.yml" "$@"
}
trap 'compose down -v --remove-orphans' EXIT

fail() {
  echo "Smoke test failed for $stack: $1" >&2
  compose ps -a
  compose logs --tail 200
  exit 1
}

compose up -d --wait --wait-timeout 900 || fail "the stack did not become healthy"

# Services without a health check count as healthy once they run, so look again later
sleep "${SETTLE_SECONDS:-30}"
crashed="$(compose ps -aq | xargs docker inspect | jq -r '
  .[]
  | select(.State.Restarting or .RestartCount > 0 or (.State.Status == "exited" and .State.ExitCode != 0))
  | .Name')"
[ -z "$crashed" ] || fail "crashed containers: $crashed"
