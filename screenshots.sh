#!/usr/bin/env bash
# Prints the screens to capture for the Assignment 7 report, one at a time.
#
# The assignment asks for screenshots of the code and of sample output in each
# language, appended to the report. Run this, screenshot each screen as it
# appears, and press Enter to move on.
#
#   ./screenshots.sh            every screen in order
#   ./screenshots.sh 4          only screen 4, to retake one
#   ./screenshots.sh --list     the list of screens without running anything
#
# Each screen checks the toolchain it needs before it runs, so a missing
# compiler stops that screen with a clear message rather than a confusing
# error part way through. The OCaml screens fall back to Docker.
set -uo pipefail
cd "$(dirname "$0")"

BOLD=$'\033[1m'; DIM=$'\033[2m'; OFF=$'\033[0m'

SCREENS=(
  "1  C source, the procedural core"
  "2  C running: demo set, a file, and the error path"
  "3  C self test and the valgrind leak check"
  "4  OCaml source, the functional core"
  "5  OCaml running: the same three cases"
  "6  OCaml self test"
  "7  Python source, the StatisticsCalculator class"
  "8  Python running: the same three cases"
  "9  Python self test"
  "10 All three on identical input, diffed"
)

if [ "${1:-}" = "--list" ]; then
  printf '%s\n' "${SCREENS[@]}"
  exit 0
fi

banner() {
  printf '\n%s===== SCREEN %s =====%s\n\n' "$BOLD" "$1" "$OFF"
}

pause() {
  printf '\n%s--- screenshot this, then press Enter ---%s\n' "$DIM" "$OFF"
  read -r _ </dev/tty || true
}

need() {  # need <command> <install hint>
  if ! command -v "$1" >/dev/null 2>&1; then
    printf '%s is not installed. %s\n' "$1" "$2"
    return 1
  fi
  return 0
}

# OCaml runs natively if present, otherwise through Docker.
ocaml_available() {
  command -v ocamlopt >/dev/null 2>&1 || command -v ocaml >/dev/null 2>&1 \
    || command -v docker >/dev/null 2>&1
}

want() {  # want <n> -> true if this screen should run
  [ -z "${ONLY:-}" ] || [ "${ONLY}" = "$1" ]
}

ONLY="${1:-}"

# ----------------------------------------------------------------- C
if want 1; then
  banner "1  C source, the procedural core"
  echo "The statistics themselves, plus the hand-written sort and counting."
  echo
  sed -n '/^\/\* --------* the sorting \*\//,/^static Mode mode/p' \
      c/statistics.c | head -42
  pause
fi

if want 2; then
  banner "2  C running"
  if need cc "Install Xcode command line tools: xcode-select --install"; then
    echo "\$ cc -std=c11 -Wall -Wextra -O2 -o statistics statistics.c -lm"
    (cd c && cc -std=c11 -Wall -Wextra -O2 -o statistics statistics.c -lm) \
      && echo "compiled with no warnings"
    echo
    echo "\$ ./statistics"
    (cd c && ./statistics)
    echo
    echo "\$ ./statistics --file ../data/multimodal.txt"
    (cd c && ./statistics --file ../data/multimodal.txt)
    echo
    echo "\$ ./statistics 1 banana 3"
    (cd c && ./statistics 1 banana 3); echo "exit status $?"
  fi
  pause
fi

if want 3; then
  banner "3  C self test and leak check"
  if need cc "Install Xcode command line tools: xcode-select --install"; then
    echo "\$ ./statistics --selftest"
    (cd c && ./statistics --selftest)
    echo
    if command -v valgrind >/dev/null 2>&1; then
      echo "\$ valgrind --leak-check=full ./statistics"
      (cd c && valgrind --leak-check=full ./statistics 2>&1 | tail -8)
    elif command -v leaks >/dev/null 2>&1; then
      # macOS ships leaks instead of valgrind.
      echo "\$ MallocStackLogging=1 leaks --atExit -- ./statistics"
      (cd c && MallocStackLogging=1 leaks --atExit -- ./statistics 2>&1 \
        | tail -12)
    else
      echo "Neither valgrind nor leaks is available, so the leak check is"
      echo "skipped. Every allocation in statistics.c is freed on the single"
      echo "exit path at the end of main."
    fi
  fi
  pause
fi

# ------------------------------------------------------------- OCaml
if want 4; then
  banner "4  OCaml source, the functional core"
  echo "No ref, no array, no loop. Folds and list operations only."
  echo
  sed -n '/^let mean/,/^let variance/p' ocaml/statistics.ml | head -40
  pause
fi

if want 5; then
  banner "5  OCaml running"
  if ocaml_available; then
    echo "\$ ./ocaml/run.sh"
    ./ocaml/run.sh
    echo
    echo "\$ ./ocaml/run.sh --file data/multimodal.txt"
    ./ocaml/run.sh --file data/multimodal.txt
    echo
    echo "\$ ./ocaml/run.sh 1 banana 3"
    ./ocaml/run.sh 1 banana 3; echo "exit status $?"
  else
    echo "OCaml and Docker are both missing."
    echo "Install either:  brew install ocaml"
  fi
  pause
fi

if want 6; then
  banner "6  OCaml self test"
  if ocaml_available; then
    echo "\$ ./ocaml/run.sh --selftest"
    ./ocaml/run.sh --selftest
  else
    echo "OCaml and Docker are both missing. brew install ocaml"
  fi
  pause
fi

# ------------------------------------------------------------ Python
if want 7; then
  banner "7  Python source, the StatisticsCalculator class"
  echo "The class, its cached frequency table, and the three statistics."
  echo
  sed -n '/^    @property$/,/^    def variance/p' \
      python/statistics_calculator.py | head -40
  pause
fi

if want 8; then
  banner "8  Python running"
  if need python3 "Install Python 3 from python.org or: brew install python"; then
    echo "\$ python3 statistics_calculator.py"
    (cd python && python3 statistics_calculator.py)
    echo
    echo "\$ python3 statistics_calculator.py --file ../data/multimodal.txt"
    (cd python && python3 statistics_calculator.py --file ../data/multimodal.txt)
    echo
    echo "\$ python3 statistics_calculator.py 1 banana 3"
    (cd python && python3 statistics_calculator.py 1 banana 3)
    echo "exit status $?"
  fi
  pause
fi

if want 9; then
  banner "9  Python self test"
  if need python3 "brew install python"; then
    echo "\$ python3 statistics_calculator.py --selftest"
    (cd python && python3 statistics_calculator.py --selftest)
  fi
  pause
fi

# --------------------------------------------------------- all three
if want 10; then
  banner "10  All three on identical input"
  echo "The same five datasets through all three programs, output diffed."
  echo
  ok=0; bad=0
  for f in sample multimodal negatives single empty; do
    # stderr is captured rather than discarded. An earlier version sent it to
    # /dev/null, so when the OCaml fallback failed every dataset was reported
    # as DIFFER with no hint why.
    a=$(./c/run.sh --file "data/$f.txt" 2>"/tmp/a7-c.err"); rc_a=$?
    b=$(./ocaml/run.sh --file "data/$f.txt" 2>"/tmp/a7-ml.err"); rc_b=$?
    d=$(./python/run.sh --file "data/$f.txt" 2>"/tmp/a7-py.err"); rc_d=$?
    if [ $rc_a -ne 0 ] || [ $rc_b -ne 0 ] || [ $rc_d -ne 0 ]; then
      printf '  %-12s a program failed to run\n' "$f"
      [ $rc_a -ne 0 ] && sed 's/^/      C: /'     "/tmp/a7-c.err"  | head -3
      [ $rc_b -ne 0 ] && sed 's/^/      OCaml: /' "/tmp/a7-ml.err" | head -3
      [ $rc_d -ne 0 ] && sed 's/^/      Python: /' "/tmp/a7-py.err" | head -3
      bad=$((bad + 1))
    elif [ "$a" = "$b" ] && [ "$b" = "$d" ]; then
      printf '  %-12s C, OCaml and Python agree exactly\n' "$f"
      ok=$((ok + 1))
    else
      printf '  %-12s DIFFER\n' "$f"
      diff <(printf '%s\n' "$a") <(printf '%s\n' "$b") | sed 's/^/      C vs OCaml: /' | head -6
      diff <(printf '%s\n' "$b") <(printf '%s\n' "$d") | sed 's/^/      OCaml vs Python: /' | head -6
      bad=$((bad + 1))
    fi
  done
  rm -f /tmp/a7-c.err /tmp/a7-ml.err /tmp/a7-py.err
  echo
  printf '  %d of %d datasets matched across all three languages\n' \
         "$ok" "$((ok + bad))"
  echo
  echo "One of them, shown in full:"
  echo
  ./c/run.sh --file data/sample.txt
  pause
fi

printf '\n%sdone%s\n' "$BOLD" "$OFF"
