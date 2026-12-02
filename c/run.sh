#!/usr/bin/env bash
# Builds and runs the C version.
#
# The working directory is deliberately left alone, so a relative path in
# --file resolves against wherever you ran this from rather than against this
# script's directory. cc is clang on macOS and gcc on Linux.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
cc -std=c11 -Wall -Wextra -O2 -o "$here/statistics" "$here/statistics.c" -lm
exec "$here/statistics" "$@"
