.PHONY: setup test coverage lint predict tune pilot gm tournament report

OPAM_EXEC := opam exec --switch=. --
MAIN := $(OPAM_EXEC) dune exec --release ./bin/main.exe --

# Local opam switch in _opam/ with every package version taken from
# mm_hidden_value.opam.locked, and the Python environment from uv.lock.
setup:
	test -d _opam || opam switch create . ocaml-base-compiler.5.4.1 --no-install -y
	opam install . --deps-only --with-test --locked -y --switch=.
	uv sync --locked

# OCaml expect and property tests, then the Python analysis tests.
test:
	$(OPAM_EXEC) dune runtest --force
	uv run pytest -q

# bisect_ppx line coverage of lib/. The dune cache is disabled so that the
# tests really run and write their coverage files.
coverage:
	rm -rf _coverage && mkdir _coverage
	BISECT_FILE=$(CURDIR)/_coverage/bisect $(OPAM_EXEC) dune runtest --force --instrument-with bisect_ppx --cache disabled
	$(OPAM_EXEC) bisect-ppx-report summary --per-file --coverage-path _coverage

lint:
	uv run ruff format --check analysis
	uv run ruff check analysis
	uv run mypy analysis/mm_analysis

# Glosten-Milgrom zero-profit quotes for the deck (PROTOCOL.md section 3).
predict:
	$(MAIN) predict

# Development: tuning seeds, then the pilot that fixes N (section 6).
tune:
	$(MAIN) tune
pilot:
	$(MAIN) pilot
	uv run python -m mm_analysis.cli pilot
	uv run python -m mm_analysis.cli rehearsal

# Glosten-Milgrom simulations and their summary (section 3).
gm:
	$(MAIN) gm-first
	$(MAIN) gm-sequential
	uv run python -m mm_analysis.cli gm

# Final tournament: sealed, runs once, N = 50,000 (PROTOCOL.md section 9).
tournament:
	@test "$(UNSEAL)" = "1" || (echo "sealed: run as UNSEAL=1 make tournament" && exit 1)
	UNSEAL=1 $(MAIN) final
report:
	uv run python -m mm_analysis.cli final
