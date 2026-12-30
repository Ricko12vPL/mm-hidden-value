.PHONY: setup test predict

OPAM_EXEC := opam exec --switch=. --

# Local opam switch in _opam/ with the versions pinned in dune-project.
setup:
	opam switch create . ocaml-base-compiler.5.4.1 --no-install -y || true
	opam install . --deps-only --with-test -y --switch=.

test:
	$(OPAM_EXEC) dune runtest --force

# Glosten-Milgrom zero-profit quotes for the deck (PROTOCOL.md section 3).
predict:
	$(OPAM_EXEC) dune exec ./bin/main.exe -- predict
