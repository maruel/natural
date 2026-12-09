# Copyright 2026 Marc-Antoine Ruel. All rights reserved.
# Use of this source code is governed under the Apache License, Version 2.0
# that can be found in the LICENSE file.

# Repository development targets and pinned static analysis tools.
.DEFAULT_GOAL := help
.PHONY: custom-gcl fix git-hooks help test test-race verify

# The custom golangci-lint binary embeds the shared project linter plugins.
# Cache it by its build inputs rather than mtime: golangci-lint builds it in a
# fresh temporary module each time.
custom-gcl:
	@version=$$(go list -m -f '{{.Version}}' github.com/golangci/golangci-lint/v2) || exit 1; \
	want=$$({ sha256sum .custom-gcl.yml | cut -d" " -f1; echo "$$version"; go env GOVERSION; } | sha256sum | cut -d" " -f1); \
	if [ -x custom-gcl ] && [ "$$want" = "$$(cat .custom-gcl.sha 2>/dev/null)" ]; then exit 0; fi; \
	echo 'Building custom-gcl with the shared project linter plugins (one-off; runs when the config, golangci-lint version, or Go toolchain changes)...'; \
	go tool golangci-lint custom --version "$$version" && echo "$$want" > .custom-gcl.sha

help:
	@printf '  %-14s - %s\n' \
		'make fix' 'Apply formatting and safe lint fixes' \
		'make verify' 'Run static checks' \
		'make test' 'Run Go tests with coverage and benchmark smoke checks' \
		'make test-race' 'Run Go tests with the race detector' \
		'make git-hooks' 'Install versioned Git hooks'

fix: custom-gcl
	@uv run --locked ruff check --quiet --fix scripts
	@uv run --locked ruff format scripts >/dev/null
	@uv run --locked python scripts/update_agents_file_index.py
	@go tool golangci-lint fmt
	@./custom-gcl run --show-stats=false --fix ./...

verify: custom-gcl
	@uv run --locked ruff check --quiet scripts
	@uv run --locked ruff format --check --quiet scripts
	@go run github.com/rhysd/actionlint/cmd/actionlint@v1.7.12
	@go tool golangci-lint fmt --diff
	@./custom-gcl run --show-stats=false ./...
	@go test -run '^$$' ./...
	@go tool addlicense -ignore '.venv/**' -ignore '.ruff_cache/**' -ignore 'third_party/**' -ignore 'vendor/**' -check .
	@uv run --locked python scripts/lint_binaries.py
	@uv run --locked python scripts/update_agents_file_index.py --check
	@go mod tidy -diff

test:
	@go test -timeout=120s -covermode=count -coverprofile coverage.txt -bench=. -benchtime=1x ./...

test-race:
	@go test -timeout=120s -race -bench=. -benchtime=1x ./...

git-hooks:
	@./scripts/install-git-hooks.sh
