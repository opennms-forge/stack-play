#!/usr/bin/env bash
# Copyright 2026 Ronny Trommer <ronny@no42.org>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Tests scripts/changed-stacks.sh in a throwaway Git repository.
set -euo pipefail

script="$(cd "$(dirname "$0")/.." && pwd)/scripts/changed-stacks.sh"
repo="$(mktemp -d)"
trap 'rm -rf "$repo"' EXIT
cd "$repo"

# Ignore the developer's Git settings, such as commit signing
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.org
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.org

bmp=minimal-bmp/container-fs/opt/opennms/deploy/minimal-horizon
all="[\"$bmp\",\"minimal-minion\",\"minimal-minion-kafka\"]"

git init -q
for stack in minimal-minion minimal-minion-kafka standalone-minion "$bmp"; do
  mkdir -p "$stack"
  touch "$stack/compose.yml"
done
touch README.md Makefile
# Git detects a rename only for files with content
echo "some setting" > minimal-minion/moved.cfg
git add .
git commit -q -m base
base="$(git rev-parse HEAD)"

failed=0

# expect <case> <base-ref> <expected output>
# Commits the changes in the working tree, compares the output, and undoes the commit.
expect() {
  local actual
  git add .
  git commit -q --allow-empty -m "$1"
  actual="$("$script" "$2")" || actual="exit code $?"
  if [ "$actual" != "$3" ]; then
    echo "FAILED: $1"
    echo "  expected: $3"
    echo "  actual:   $actual"
    failed=1
  fi
  git reset -q --hard "$base"
}

echo x > minimal-minion-kafka/compose.yml
expect prefix "$base" '["minimal-minion-kafka"]'

echo x > "$bmp/extra.cfg"
expect nested "$base" "[\"$bmp\"]"

echo x > README.md
expect "docs only" "$base" '[]'

echo x > standalone-minion/compose.yml
expect excluded "$base" '[]'

rm -r minimal-minion
expect deleted "$base" '[]'

mv minimal-minion/moved.cfg minimal-minion-kafka/moved.cfg
expect moved "$base" '["minimal-minion","minimal-minion-kafka"]'

echo x > Makefile
expect tooling "$base" "$all"

expect "missing base" 0000000000000000000000000000000000000000 "$all"

exit "$failed"
