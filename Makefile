.PHONY: setup test coverage predict

OPAM_EXEC := opam exec --switch=. --

# Local opam switch in _opam/ with every package version taken from
# mm_hidden_value.opam.locked.
setup:
	test -d _opam || opam switch create . ocaml-base-compiler.5.4.1 --no-install -y
	opam install . --deps-only --with-test --locked -y --switch=.

test:
	$(OPAM_EXEC) dune runtest --force

# bisect_ppx line coverage of lib/. The dune cache is disabled so that the
# tests really run and write their coverage files.
coverage:
	rm -rf _coverage && mkdir _coverage
	BISECT_FILE=$(CURDIR)/_coverage/bisect $(OPAM_EXEC) dune runtest --force --instrument-with bisect_ppx --cache disabled
	$(OPAM_EXEC) bisect-ppx-report summary --per-file --coverage-path _coverage

# Glosten-Milgrom zero-profit quotes for the deck (PROTOCOL.md section 3).
predict:
	$(OPAM_EXEC) dune exec ./bin/main.exe -- predict
