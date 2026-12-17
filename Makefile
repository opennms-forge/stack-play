# Copyright 2026 Ronny Trommer <ronny@no42.org>
# SPDX-License-Identifier: GPL-3.0-or-later

.PHONY: check
check: ## Validate every Compose file and the scripts
	@git ls-files ':(glob)**/compose.yml' | while read -r file; do \
		echo "$$file"; \
		docker compose -f "$$file" config -q || exit 1; \
	done
	shellcheck scripts/*.sh tests/*.sh
	tests/changed-stacks.sh

.PHONY: changed-stacks
changed-stacks: ## Print the stacks changed since BASE as JSON
	@scripts/changed-stacks.sh "$(BASE)"
