(lang dune 3.25)

(name mm_hidden_value)

(generate_opam_files true)

(source
 (github Ricko12vPL/mm-hidden-value))

(authors "Ricko12vPL")

(maintainers "Ricko12vPL")

(license MIT)

(package
 (name mm_hidden_value)
 (synopsis "Market-making tournament in a hidden-value card game")
 (depends
  (ocaml (= 5.4.1))
  (dune (= 3.25.0))
  (core (= v0.17.2))
  (ppx_expect (= v0.17.3))
  (qcheck-core (= 0.91))
  (bisect_ppx (and :with-test (= 2.8.3)))))
