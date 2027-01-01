.DEFAULT_GOAL := help
.NOTPARALLEL:
.PHONY: help linux windows check test lint format dast verify

help:
	@printf '%s\n' \
		'make linux    Run Odin tests and build for Linux with Podman' \
		'make windows  Run Odin tests and cross-compile for Windows with Podman' \
		'make check    Check Odin file and procedure lengths' \
		'make test     Run the Python quality tests' \
		'make lint     Run lint checks' \
		'make format   Run the formatter' \
		'make dast     Run Nuclei against the local CLI fixture' \
		'make verify   Run policy checks, Python tests, lint and both builds'

linux windows:
	bash scripts/build.sh $@

check:
	python3 -m quality.check

test:
	python3 -m unittest discover -s quality

lint:
	bash ci/lint.sh

format:
	bash ci/format.sh

dast:
	bash ci/dast.sh

verify: check test lint linux windows dast
	bash scripts/verify-model.sh
