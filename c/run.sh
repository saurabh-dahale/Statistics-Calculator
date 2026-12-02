#!/usr/bin/env bash
# Builds and runs the C version. cc is clang on macOS and gcc on Linux, and
# both accept these flags.
set -euo pipefail
cd "$(dirname "$0")"
cc -std=c11 -Wall -Wextra -O2 -o statistics statistics.c -lm
./statistics "$@"
