#!/usr/bin/env bash
# Builds and runs the OCaml version.
#
# ocamlfind and dune are not needed: the program uses nothing outside the
# standard library, so the compiler alone is enough. If OCaml is not
# installed, falls back to the official Docker image.
set -euo pipefail
cd "$(dirname "$0")"

if command -v ocamlfind >/dev/null 2>&1 || command -v ocamlopt >/dev/null 2>&1; then
  ocamlopt -w +a-4-9-40-41-42-44-45-70 -o statistics statistics.ml
  ./statistics "$@"
elif command -v ocaml >/dev/null 2>&1; then
  # The bytecode toplevel can run the file directly, no build step.
  ocaml statistics.ml "$@"
else
  echo "OCaml is not installed, running in Docker instead." >&2
  echo "To install it natively: brew install ocaml" >&2
  docker run --rm -v "$PWD":/src -w /src ocaml/opam:debian-12-ocaml-4.14 \
    bash -c 'ocamlfind ocamlopt -o statistics statistics.ml 2>/dev/null \
             || ocamlopt -o statistics statistics.ml; ./statistics '"$*"
fi
