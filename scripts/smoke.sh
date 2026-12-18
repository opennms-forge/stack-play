#!/usr/bin/env bash
# Copyright 2026 Ronny Trommer <ronny@no42.org>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Starts one stack, checks that it stays up, and removes it with its volumes.
# Exits with 0 if the stack is healthy and 1 if not.
#
# Usage: smoke.sh <stack-dir>
# ENGINE: docker or podman, default docker
# SETTLE_SECONDS: time between "healthy" and the second look, default 30
set -euo pipefail

stack="${1:?usage: smoke.sh <stack-dir>}"
engine="${ENGINE:-docker}"
case "$engine" in
  docker) compose=(docker compose) ;;
  podman) compose=(podman-compose) ;;
  *) echo "ENGINE must be docker or podman, not $engine" >&2; exit 1 ;;
esac

# The default project name is the directory name, which can belong to a stack the user
# is running. The cleanup would then delete its volumes.
project="stack-play-smoke"
compose+=(-p "$project" -f "$stack/compose.yml")
trap '"${compose[@]}" down -v --remove-orphans' EXIT

# Prints the containers of the stack as a JSON array, in the inspect format of the engine
containers() {
  local ids
  ids="$("$engine" ps -aq --filter "label=com.docker.compose.project=$project")"
  if [ -n "$ids" ]; then xargs "$engine" inspect <<< "$ids"; else echo '[]'; fi
}

# Starts the stack and waits until it is healthy. Fails if that takes more than 15 minutes.
start() {
  if [ "$engine" = docker ]; then
    "${compose[@]}" up -d --wait --wait-timeout 900
    return
  fi

  # podman-compose 1.5.0, the version in EPEL, has no --wait. It returns when the last
  # container has started, and never if a dependency does not become healthy.
  local deadline=$((SECONDS + 900)) health
  timeout 900 "${compose[@]}" up -d || return
  while [ "$SECONDS" -lt "$deadline" ]; do
    health="$(containers | jq -r '
      if length == 0 or any(.[]; .State.Health.Status == "unhealthy") then "unhealthy"
      elif any(.[]; .State.Health.Status == "starting") then "starting"
      else "healthy" end')"
    case "$health" in
      healthy) return 0 ;;
      unhealthy) return 1 ;;
    esac
    sleep 5
  done
  return 1
}

fail() {
  echo "Smoke test failed for $stack: $1" >&2
  "$engine" ps -a --filter "label=com.docker.compose.project=$project"
  "${compose[@]}" logs --tail 200
  # A health check writes to the engine, not to the container log
  containers | jq -r '.[] | select(.State.Health.Status == "unhealthy")
    | "Last health check of \(.Name):", (.State.Health.Log[-1:][] | .Output)'
  exit 1
}

start || fail "the stack did not become healthy"

# Services without a health check count as healthy once they run, so look again later
sleep "${SETTLE_SECONDS:-30}"
crashed="$(containers | jq -r '
  .[]
  | select(.State.Restarting or .RestartCount > 0 or (.State.Status == "exited" and .State.ExitCode != 0))
  | .Name')"
[ -z "$crashed" ] || fail "crashed containers: $crashed"
