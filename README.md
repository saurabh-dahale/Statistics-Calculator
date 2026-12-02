# Statistics Calculator: one problem, three paradigms

Mean, median and mode over a list of integers, implemented three times:
procedurally in C, functionally in OCaml, and object-orientedly in Python.
MSCS-632, Advanced Programming Languages, Assignment 7.

The point is not the statistics. It is that the same problem forces different
decisions in each paradigm, and the clearest place to see that is how each
language answers one question: what is the mean of an empty list?

| | C | OCaml | Python |
|---|---|---|---|
| Answer to the empty list | `NaN`, a value that propagates | `None`, absence in the type | `StatisticsError`, raised |
| Counting for the mode | sort a copy, walk the runs | sort, group runs, fold | one pass into a `dict` |
| Where the data lives | a `malloc`ed block, passed with its length | an immutable list, passed by value | a tuple field inside the object |
| Who frees it | the caller, on one exit path | the garbage collector | the garbage collector |
| Lines of source | 461 | 320 | 354 |
| Of those, not blank or comment | 336 | 234 | 273 |

## Layout

```
c/statistics.c                   procedural, single file, manual memory
ocaml/statistics.ml              functional, no mutable state anywhere
python/statistics_calculator.py  the StatisticsCalculator class
data/                            the five datasets used for cross-checking
screenshots.sh                   the screens captured for the report
```

Each language has a `run.sh` that builds and runs it with no arguments
needed. None of them changes the working directory, so a relative path given
to `--file` resolves against wherever you ran the script from.

## Running

```bash
./c/run.sh                          # the built-in demonstration set
./c/run.sh 7 3 9 3 14               # integers as arguments
./c/run.sh --file data/sample.txt   # whitespace-separated integers
cat data/sample.txt | ./c/run.sh --stdin
./c/run.sh --selftest               # the built-in checks
```

The same four forms work for `./ocaml/run.sh` and `./python/run.sh`.

### Requirements

- **C**: any C11 compiler. `cc` is clang on macOS and gcc on Linux.
- **OCaml**: 4.14 or later. `run.sh` uses `ocamlopt` if present, falls back to
  the bytecode toplevel, and failing both runs the official Docker image,
  which mounts the repository root so that relative `--file` paths still
  resolve. The program uses nothing outside the standard library, so neither
  `dune` nor `opam` packages are needed.
- **Python**: 3.8 or later. No dependencies. The standard library's
  `statistics` module is deliberately not used, since implementing the three
  statistics is the assignment.

## What each one computes

Beyond the three required statistics, each version also reports the sample
variance with Bessel's correction, the standard deviation, and the range.
All three handle an empty list, a single value, a list where every value
occurs once, and a multi-way tie for the mode.

```
$ ./c/run.sh --file data/multimodal.txt
input  n=6  [4, 4, 9, 9, 2, 7]
  mean     5.8333
  median   5.5000
  mode     [4, 9]  (each appears 2 times, 2-way tie)
  variance 8.5667
  std dev  2.9269
  range    2 to 9, spread 7
```

## Verification

The three implementations are held to byte-identical output, which is what
makes the paradigm comparison meaningful: any difference in the reports would
be a difference in behaviour rather than in style.

- **53 built-in checks**: 13 in C, 18 in OCaml, 22 in Python. Run
  `--selftest` in each. The extra Python checks cover its constructor
  rejecting floats and booleans and its snapshot being independent of the
  caller's list, which are class invariants the other two have no equivalent
  for.
- **Five shared datasets** in `data/`, diffed across all three. Screen 10 of
  `screenshots.sh` runs that comparison.
- **300 random datasets**, sizes 0 to 101 and values spanning four magnitudes,
  piped through all three. All 300 agreed.
- **Leak check**: valgrind reports zero errors and zero bytes still reachable
  on every input path of the C version, including the error paths.

## Notes on the implementations

**C.** `qsort` and any hash table are avoided on purpose, since the assignment
asks for the sorting and counting to be written directly. Insertion sort over
a copy keeps the caller's array in its original order. The mode needs two
passes over the sorted copy, one to find the highest frequency and one to
collect every value reaching it, so the result array can be allocated at
exactly the right size instead of guessed at. `strtol` rather than `atoi`,
because `atoi` returns zero both for `"0"` and for `"banana"`. Every early
exit in `main` jumps to one label that frees.

**OCaml.** No `ref`, no array, no mutable record field and no loop, with one
exception: reading a stream is input and output rather than computation, and
that loop is four lines with everything downstream of it pure. The mean folds
the sum and the count together so the list is traversed once. `List.nth` in
the median is linear, which is the one place the functional version does
measurably more work than the C version's constant-time index, and it is left
in rather than worked around because the alternative stops being idiomatic.

**Python.** The constructor copies its input into a tuple, so an instance
cannot be corrupted by a caller mutating the list it passed in, and the
`values` property hands back a copy for the same reason. The frequency table
and the sorted order are each computed once and cached on the instance, which
is state the other two versions have nowhere to put. `bool` is rejected
explicitly, because it is a subclass of `int` in Python and `True` would
otherwise count as 1.
