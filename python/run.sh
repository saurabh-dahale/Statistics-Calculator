#!/usr/bin/env bash
# Runs the Python version. No dependencies beyond the standard library, and
# the standard library's statistics module is deliberately not used.
#
# The working directory is left alone so relative --file paths resolve against
# wherever you ran this from.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
exec python3 "$here/statistics_calculator.py" "$@"
