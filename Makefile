.PHONY: setup test predict

OPAM_EXEC := opam exec --switch=. --

# Local opam switch in _opam/ with every package version taken from
# mm_hidden_value.opam.locked.
setup:
	test -d _opam || opam switch create . ocaml-base-compiler.5.4.1 --no-install -y
	opam install . --deps-only --with-test --locked -y --switch=.

test:
	$(OPAM_EXEC) dune runtest --force

# Glosten-Milgrom zero-profit quotes for the deck (PROTOCOL.md section 3).
predict:
	$(OPAM_EXEC) dune exec ./bin/main.exe -- predict
