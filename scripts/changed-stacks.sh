#!/usr/bin/env bash
# Copyright 2026 Ronny Trommer <ronny@no42.org>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Prints the stacks to start for the changes between a base commit and HEAD, as a
# JSON array of directories. A change to the tooling itself affects every stack, and
# so does a base commit that does not exist, for example after a force push.
#
# Usage: changed-stacks.sh <base-ref>
set -euo pipefail

base="${1:?usage: changed-stacks.sh <base-ref>}"

if git rev-parse -q --verify "$base^{commit}" > /dev/null; then
  # With rename detection, a file moved to another stack would not count for the old one
  changed="$(git diff --no-renames --name-only "$base" HEAD)"
else
  changed=Makefile
fi

# standalone-minion is left out. Its health check needs a Core to connect to, so it
# never turns healthy on its own.
git ls-files ':(glob)**/compose.yml' | jq -Rnc --arg changed "$changed" '
  ($changed | split("\n")) as $paths
  | any($paths[]; . == "Makefile" or startswith("scripts/") or startswith(".github/workflows/")) as $tooling
  | [ inputs
      | rtrimstr("/compose.yml")
      | select(. != "standalone-minion")
      | select($tooling or (. as $stack | any($paths[]; startswith($stack + "/"))))
    ]
  | sort'
