#!/usr/bin/env python3
"""Mean, median and mode for a list of integers, written object-orientedly.

The assignment asks for a StatisticsCalculator class with each statistic
encapsulated in a method, using Python's list and dictionary structures. So
the data lives inside the object rather than being passed from procedure to
procedure as in the C version, and the methods read self._values rather than
taking it as a parameter. The dictionary does the counting that C had to do
by sorting and walking runs, and that OCaml did by grouping a sorted list.

Nothing here imports the standard library's statistics module. The point of
the assignment is to implement the three statistics, not to call them.

Usage:  python3 statistics_calculator.py                  the demo set
        python3 statistics_calculator.py 7 3 9 3 14       integers as arguments
        python3 statistics_calculator.py --file nums.txt  from a file
        cat nums.txt | python3 statistics_calculator.py --stdin
        python3 statistics_calculator.py --selftest       the checks below
"""

from __future__ import annotations

import sys


class StatisticsError(ValueError):
    """Raised when a statistic is not defined for the data it was asked for.

    C returned NaN for this case and OCaml returned None. Python's idiom is an
    exception, which is the third of three answers to the same question and
    the clearest single illustration of how the paradigms differ.
    """


class StatisticsCalculator:
    """Descriptive statistics over an immutable snapshot of a list of ints.

    The constructor copies and validates its input, so an instance cannot be
    put into a bad state by a caller mutating the list it passed in. Every
    statistic is a method on this class, and the frequency table that mode
    needs is computed once and cached, because median and mode would otherwise
    each pay for their own pass.
    """

    def __init__(self, values):
        validated = []
        for i, v in enumerate(values):
            # bool is a subclass of int in Python, so True would otherwise be
            # accepted as 1. A statistic over booleans is almost certainly a
            # mistake by the caller.
            if isinstance(v, bool) or not isinstance(v, int):
                raise StatisticsError(
                    f"element {i} is {v!r}, which is not an integer")
            validated.append(v)
        self._values = tuple(validated)   # a tuple, so the snapshot is fixed
        self._freq_cache = None
        self._sorted_cache = None

    # ------------------------------------------------------------ dunder

    def __len__(self):
        return len(self._values)

    def __repr__(self):
        return f"StatisticsCalculator({list(self._values)!r})"

    def __eq__(self, other):
        if not isinstance(other, StatisticsCalculator):
            return NotImplemented
        return self._values == other._values

    # ----------------------------------------------------------- helpers

    @property
    def values(self):
        """The data as a list. A copy, so a caller cannot reach in and edit."""
        return list(self._values)

    @property
    def sorted_values(self):
        """The data in ascending order, sorted once and kept."""
        if self._sorted_cache is None:
            self._sorted_cache = sorted(self._values)
        return list(self._sorted_cache)

    @property
    def frequencies(self):
        """A dictionary of value to count, built once and kept.

        This is the structure C and OCaml had to do without. Counting here is
        one pass over the data and a dictionary lookup per element, against
        the sort plus run-walk both other versions needed.
        """
        if self._freq_cache is None:
            table = {}
            for v in self._values:
                table[v] = table.get(v, 0) + 1
            self._freq_cache = table
        return dict(self._freq_cache)

    def _require_values(self, what, minimum=1):
        if len(self._values) < minimum:
            raise StatisticsError(
                f"{what} is undefined for {len(self._values)} value"
                f"{'' if len(self._values) == 1 else 's'}")

    # -------------------------------------------------------- statistics

    def mean(self):
        """The arithmetic mean."""
        self._require_values("mean")
        return sum(self._values) / len(self._values)

    def median(self):
        """The middle value, or the average of the two middle values."""
        self._require_values("median")
        ordered = self._sorted_cache if self._sorted_cache else self.sorted_values
        n = len(ordered)
        mid = n // 2
        if n % 2 == 1:
            return float(ordered[mid])
        return (ordered[mid - 1] + ordered[mid]) / 2.0

    def mode(self):
        """Every value tied for most frequent, with that frequency.

        Returns (values, frequency) with values in ascending order, so the
        output matches the C and OCaml versions exactly.
        """
        self._require_values("mode")
        table = self.frequencies
        best = max(table.values())
        winners = sorted(v for v, count in table.items() if count == best)
        return winners, best

    def variance(self):
        """The sample variance, with Bessel's correction."""
        self._require_values("variance", minimum=2)
        mu = self.mean()
        return sum((v - mu) ** 2 for v in self._values) / (len(self._values) - 1)

    def standard_deviation(self):
        """The square root of the sample variance."""
        return self.variance() ** 0.5

    def value_range(self):
        """The lowest and highest values. Named to avoid shadowing range."""
        self._require_values("range")
        return min(self._values), max(self._values)

    # ------------------------------------------------------------ output

    def summary(self):
        """Every statistic as text, in the layout the other two versions use.

        Each line is built by asking for one statistic and catching the one
        error it may raise, which keeps the undefined cases in one place
        instead of scattering length checks through the method bodies.
        """
        lines = [f"input  n={len(self._values)}  "
                 f"[{', '.join(str(v) for v in self._values)}]"]
        if not self._values:
            lines.append("  the list is empty, so no statistic is defined")
            return "\n".join(lines)

        def numeric(label, method):
            try:
                return f"  {label:<8} {method():.4f}"
            except StatisticsError:
                return f"  {label:<8} undefined for this input"

        lines.append(numeric("mean", self.mean))
        lines.append(numeric("median", self.median))

        winners, freq = self.mode()
        note = f"each appears {freq} time{'' if freq == 1 else 's'}"
        if len(winners) > 1:
            note += f", {len(winners)}-way tie"
        if freq == 1:
            note += ", so every value is equally common"
        lines.append(f"  {'mode':<8} [{', '.join(str(v) for v in winners)}]"
                     f"  ({note})")

        lines.append(numeric("variance", self.variance))
        lines.append(numeric("std dev", self.standard_deviation))

        low, high = self.value_range()
        lines.append(f"  {'range':<8} {low} to {high}, spread {high - low}")
        return "\n".join(lines)

    # ----------------------------------------------------- constructors

    @classmethod
    def from_text(cls, text):
        """Builds an instance from whitespace-separated integers.

        A class method rather than a free function, so the parsing that
        belongs to this type lives on this type.
        """
        values = []
        for token in text.split():
            try:
                values.append(int(token))
            except ValueError:
                raise StatisticsError(f"'{token}' is not an integer") from None
        return cls(values)

    @classmethod
    def from_file(cls, path):
        try:
            with open(path, "r", encoding="utf-8") as handle:
                return cls.from_text(handle.read())
        except OSError:
            raise StatisticsError(f"cannot open {path}") from None


# ---------------------------------------------------------------- selftest

def selftest():
    """The same cases the C and OCaml versions check, plus the Python-only
    ones: the class refuses bad input and does not leak its internals."""
    print("self test")
    cases = []

    def check(name, got, want):
        cases.append((name, got, want))

    def shown(f):
        try:
            return f"{f():.6f}"
        except StatisticsError:
            return "undefined"

    odd = StatisticsCalculator([5, 1, 3])
    check("mean of odd length", shown(odd.mean), "3.000000")
    check("median of odd length", shown(odd.median), "3.000000")
    check("median of even length",
          shown(StatisticsCalculator([4, 1, 3, 2]).median), "2.500000")

    neg = StatisticsCalculator([-5, -1, -5, 12, 0, 3, -1])
    check("mean with negatives", shown(neg.mean), f"{3 / 7:.6f}")
    check("median with negatives", shown(neg.median), "-1.000000")

    one = StatisticsCalculator([42])
    check("mean of one value", shown(one.mean), "42.000000")
    check("variance of one value", shown(one.variance), "undefined")

    empty = StatisticsCalculator([])
    check("mean of empty list", shown(empty.mean), "undefined")
    check("median of empty list", shown(empty.median), "undefined")

    check("variance when all equal",
          shown(StatisticsCalculator([8, 8, 8, 8]).variance), "0.000000")
    check("variance, known set",
          shown(StatisticsCalculator([2, 4, 4, 4, 5, 5, 7, 9]).variance),
          f"{32 / 7:.6f}")

    def mode_str(calc):
        try:
            winners, freq = calc.mode()
            return f"[{', '.join(str(v) for v in winners)}] x{freq}"
        except StatisticsError:
            return "none"

    check("single mode",
          mode_str(StatisticsCalculator([7, 3, 9, 3, 14, 7, 3, 1, 9, 20])),
          "[3] x3")
    check("two-way tie", mode_str(StatisticsCalculator([4, 4, 9, 9, 2, 7])),
          "[4, 9] x2")
    check("no repeats", mode_str(StatisticsCalculator([1, 2, 3])),
          "[1, 2, 3] x1")
    check("mode of empty list", mode_str(empty), "none")

    check("frequency table",
          str(StatisticsCalculator([1, 1, 2]).frequencies), "{1: 2, 2: 1}")
    check("parsing rejects junk",
          _caught(lambda: StatisticsCalculator.from_text("1 banana")),
          "rejected")
    check("constructor rejects a float",
          _caught(lambda: StatisticsCalculator([1, 2.5])), "rejected")
    check("constructor rejects a bool",
          _caught(lambda: StatisticsCalculator([1, True])), "rejected")

    # The snapshot must be independent of the list the caller passed in, and
    # the values property must not hand back something a caller can mutate.
    source = [1, 2, 3]
    calc = StatisticsCalculator(source)
    source.append(999)
    check("snapshot ignores later edits", str(calc.values), "[1, 2, 3]")
    calc.values.append(999)
    check("values property is a copy", str(calc.values), "[1, 2, 3]")
    check("equality compares data",
          str(StatisticsCalculator([1, 2]) == StatisticsCalculator([1, 2])),
          "True")

    failed = 0
    for name, got, want in cases:
        if got == want:
            print(f"  ok   {name:<28} {got}")
        else:
            failed += 1
            print(f"  FAIL {name:<28} got {got}, wanted {want}")
    print(f"{len(cases)} checks, {failed} failed")
    return 0 if failed == 0 else 1


def _caught(thunk):
    try:
        thunk()
        return "accepted"
    except StatisticsError:
        return "rejected"


# -------------------------------------------------------------------- main

DEMO = [7, 3, 9, 3, 14, 7, 3, 1, 9, 20]

USAGE = ("usage: statistics_calculator.py [integers...]\n"
         "       statistics_calculator.py --file PATH\n"
         "       statistics_calculator.py --stdin\n"
         "       statistics_calculator.py --selftest")


def main(argv):
    args = argv[1:]
    try:
        if not args:
            print("no input given, using the built-in demonstration set")
            calc = StatisticsCalculator(DEMO)
        elif args[0] == "--selftest":
            return selftest()
        elif args[0] == "--help":
            print(USAGE)
            return 0
        elif args[0] == "--stdin":
            calc = StatisticsCalculator.from_text(sys.stdin.read())
        elif args[0] == "--file":
            if len(args) < 2:
                print(USAGE, file=sys.stderr)
                return 2
            calc = StatisticsCalculator.from_file(args[1])
        else:
            calc = StatisticsCalculator.from_text(" ".join(args))
    except StatisticsError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2

    print(calc.summary())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
