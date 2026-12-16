SHELL := /usr/bin/env bash
.ONESHELL:
.SHELLFLAGS := -euo pipefail -c

.PHONY: help deps-check lint-workflows lint-dockerfiles test validate

help:
	@printf "%s\n" \
		"Targets:" \
		"  make deps-check        Check local validation tools" \
		"  make lint-workflows    Parse and lint .github/workflows/*.yml" \
		"  make lint-dockerfiles  Validate dockerfiles/* structure and syntax" \
		"  make test              Run workflow and Dockerfile test suites" \
		"  make validate          Run deps-check, lint-workflows, lint-dockerfiles, and test"

deps-check:
	@for cmd in git ruby docker; do \
		if ! command -v "$$cmd" >/dev/null 2>&1; then \
			echo "ERROR: Missing required tool: $$cmd" >&2; \
			exit 1; \
		fi; \
	done
	@for opt in actionlint hadolint yamllint; do \
		if command -v "$$opt" >/dev/null 2>&1; then \
			echo "Optional tool present: $$opt"; \
		else \
			echo "Optional tool missing (skipped when absent): $$opt"; \
		fi; \
	done

lint-workflows:
	@if [[ ! -d .github/workflows ]] || ! compgen -G ".github/workflows/*.yml" >/dev/null; then \
		echo "ERROR: No workflow files found in .github/workflows/" >&2; \
		exit 1; \
	fi
	@for f in .github/workflows/*.yml; do \
		ruby -ryaml -e 'YAML.safe_load(File.read(ARGV[0]), permitted_classes: [], aliases: false)' "$$f"; \
	done
	@if command -v yamllint >/dev/null 2>&1; then \
		yamllint .github/workflows/*.yml; \
	fi
	@if command -v actionlint >/dev/null 2>&1; then \
		actionlint .github/workflows/*.yml; \
	fi
	@echo "Workflow YAML lint passed."

lint-dockerfiles:
	@if [[ ! -d dockerfiles ]] || ! compgen -G "dockerfiles/*.Dockerfile" >/dev/null; then \
		echo "ERROR: No Dockerfiles found in dockerfiles/" >&2; \
		exit 1; \
	fi
	@if docker info >/dev/null 2>&1 && docker buildx version >/dev/null 2>&1; then \
		for f in dockerfiles/*.Dockerfile; do \
			docker buildx build --check -f "$$f" dockerfiles; \
		done; \
	else \
		echo "Docker daemon not running; skipping docker buildx --check."; \
	fi
	@if command -v hadolint >/dev/null 2>&1; then \
		hadolint dockerfiles/*.Dockerfile; \
	fi
	@echo "Dockerfile lint completed."

test:
	@bash tests/test-workflows.sh
	@bash tests/test-dockerfiles.sh

validate: deps-check lint-workflows lint-dockerfiles test
	@echo "All ci-templates checks passed."
