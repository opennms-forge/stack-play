# Copyright 2026 Ronny Trommer <ronny@no42.org>
# SPDX-License-Identifier: GPL-3.0-or-later

.PHONY: check
check: ## Validate every Compose file and the scripts
	@git ls-files ':(glob)**/compose.yml' | while read -r file; do \
		echo "$$file"; \
		docker compose -f "$$file" config -q || exit 1; \
	done
	shellcheck -S warning scripts/*.sh tests/*.sh
	tests/changed-stacks.sh
	tests/send-flows.py

.PHONY: changed-stacks
changed-stacks: ## Print the stacks changed since BASE as JSON
	@scripts/changed-stacks.sh "$$BASE"

.PHONY: smoke
smoke: ## Start STACK with ENGINE (docker or podman), check that it stays up, and remove it
	@test -n "$$STACK" || { echo "usage: make smoke STACK=<dir> [ENGINE=docker|podman]" >&2; exit 1; }
	scripts/smoke.sh "$$STACK"

.PHONY: test-smoke
test-smoke: ## Test the smoke test itself with ENGINE
	tests/smoke.sh

.PHONY: install-podman-compose
install-podman-compose: ## Install podman-compose in the version that EPEL 10 ships
	pipx install podman-compose==1.5.0
