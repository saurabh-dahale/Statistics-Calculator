#!/usr/bin/env bash
# Builds and runs the OCaml version.
#
# Nothing outside the standard library is used, so the compiler alone is
# enough: no dune, no opam packages. If OCaml is not installed, falls back to
# the official Docker image.
#
# The working directory is left alone, so a relative path in --file resolves
# against wherever you ran this from. The Docker fallback preserves that by
# mounting the repository root and setting the container's working directory
# to the same place inside it.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$here/.." && pwd)"

if command -v ocamlopt >/dev/null 2>&1; then
  ocamlopt -w +a-4-9-40-41-42-44-45-70 \
           -I "$here" -o "$here/statistics" "$here/statistics.ml" >/dev/null
  exec "$here/statistics" "$@"
elif command -v ocaml >/dev/null 2>&1; then
  # The bytecode toplevel runs the source directly, with no build step.
  exec ocaml "$here/statistics.ml" "$@"
elif command -v docker >/dev/null 2>&1; then
  echo "OCaml is not installed, running in Docker instead." >&2
  echo "To install it natively: brew install ocaml" >&2
  # Map the current directory to its place inside the mounted repository, so
  # that ../data/sample.txt means the same thing inside the container. An
  # earlier version mounted only ocaml/, which put ../data outside the
  # container and made every --file path fail with "cannot open".
  cwd="$(pwd -P)"
  case "$cwd" in
    "$repo_root") workdir="/src" ;;
    "$repo_root"/*) workdir="/src/${cwd#"$repo_root"/}" ;;
    *) echo "note: running from outside the repository, so relative --file" >&2
       echo "      paths will not resolve. Use an absolute path, or cd in." >&2
       workdir="/src" ;;
  esac
  # The build happens in /tmp so no root-owned object files are left in the
  # mounted tree, and the arguments are passed positionally rather than
  # interpolated, so a path containing a space survives.
  DOCKER_CLI_HINTS=false exec docker run --rm \
    -v "$repo_root":/src -w "$workdir" \
    ocaml/opam:debian-12-ocaml-4.14 \
    bash -c '
      set -e
      command -v ocamlopt >/dev/null 2>&1 || eval "$(opam env)"
      cp /src/ocaml/statistics.ml /tmp/statistics.ml
      ocamlopt -w +a-4-9-40-41-42-44-45-70 \
               -o /tmp/statistics /tmp/statistics.ml >/dev/null
      exec /tmp/statistics "$@"
    ' -- "$@"
else
  echo "Neither OCaml nor Docker is available." >&2
  echo "Install OCaml with: brew install ocaml" >&2
  exit 127
fi
