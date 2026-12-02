#!/usr/bin/env bash
# Runs the Python version. No dependencies beyond the standard library, and
# the standard library's statistics module is deliberately not used.
set -euo pipefail
cd "$(dirname "$0")"
python3 statistics_calculator.py "$@"
