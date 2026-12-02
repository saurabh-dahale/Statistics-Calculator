/* statistics.c
 *
 * Mean, median and mode for a list of integers, written procedurally.
 *
 * The assignment asks for a procedural approach with manual memory management
 * and sorting and counting written out rather than taken from a library, so
 * nothing here is borrowed from qsort or from a hash table. The program is
 * deliberately a sequence of functions that take a buffer and a length and
 * return a value, which is what separates it from the OCaml and Python
 * versions in this repository: there is no immutable pipeline and no object,
 * only data in a block of memory and procedures that walk over it.
 *
 * Build:  cc -std=c11 -Wall -Wextra -O2 -o statistics statistics.c -lm
 * Usage:  ./statistics                 the built-in demonstration set
 *         ./statistics 7 3 9 3 14      integers given as arguments
 *         ./statistics --file nums.txt whitespace-separated integers
 *         cat nums.txt | ./statistics --stdin
 *         ./statistics --selftest      the checks in main_selftest below
 */

#include <ctype.h>
#include <errno.h>
#include <limits.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* ------------------------------------------------------------------ types */

/* The mode can be several values at once, so it cannot be returned by value
   like the mean. The caller owns values and must free it. */
typedef struct {
    int *values;
    size_t count;      /* how many distinct values tie for most frequent */
    long frequency;    /* how often each of them occurs */
} Mode;

/* A growable buffer of integers. C has no list type, so one is written out
   here; the equivalent in the other two versions is a language primitive. */
typedef struct {
    int *data;
    size_t len;
    size_t cap;
} IntVec;

static void vec_init(IntVec *v)
{
    v->data = NULL;
    v->len = 0;
    v->cap = 0;
}

/* Returns 0 on success and -1 if the allocation failed, leaving v untouched. */
static int vec_push(IntVec *v, int x)
{
    if (v->len == v->cap) {
        size_t cap = v->cap ? v->cap * 2 : 16;
        int *grown = realloc(v->data, cap * sizeof *grown);
        if (grown == NULL)
            return -1;              /* the old block is still valid */
        v->data = grown;
        v->cap = cap;
    }
    v->data[v->len++] = x;
    return 0;
}

static void vec_free(IntVec *v)
{
    free(v->data);
    vec_init(v);
}

/* ------------------------------------------------------------ the sorting */

/* Insertion sort, written out rather than calling qsort, because the
   assignment asks for the sorting logic to be implemented directly. It sorts
   a copy so that the caller's array keeps its original order, which matters
   because the mode is reported in the order the values were first seen. */
static void sort_ints(int *a, size_t n)
{
    for (size_t i = 1; i < n; i++) {
        int key = a[i];
        size_t j = i;
        while (j > 0 && a[j - 1] > key) {
            a[j] = a[j - 1];
            j--;
        }
        a[j] = key;
    }
}

/* --------------------------------------------------------- the statistics */

/* Every function below takes the array and its length, which is the whole
   procedural interface: the data and the procedures are separate, and the
   length has to travel alongside the pointer because C cannot ask an array
   how long it is. */

static double mean(const int *a, size_t n)
{
    /* The sum is accumulated in a long long rather than an int, because ten
       million values near INT_MAX would overflow an int sum and C would not
       say so. */
    long long sum = 0;
    for (size_t i = 0; i < n; i++)
        sum += a[i];
    return (double)sum / (double)n;
}

/* The median of an even-length list is the average of the two middle values,
   so the return type is double even though the input is integers. */
static double median(const int *a, size_t n)
{
    int *copy = malloc(n * sizeof *copy);
    if (copy == NULL)
        return NAN;
    memcpy(copy, a, n * sizeof *copy);
    sort_ints(copy, n);

    double result;
    if (n % 2 == 1)
        result = (double)copy[n / 2];
    else
        result = ((double)copy[n / 2 - 1] + (double)copy[n / 2]) / 2.0;

    free(copy);
    return result;
}

/* Counting without a hash table: sort a copy, then walk the runs. Each run of
   equal values is one distinct value, and the run length is its frequency.
   Two passes, so the winners can be collected into an array of exactly the
   right size rather than a guess. */
static Mode mode(const int *a, size_t n)
{
    Mode m = { NULL, 0, 0 };
    if (n == 0)
        return m;

    int *copy = malloc(n * sizeof *copy);
    if (copy == NULL)
        return m;
    memcpy(copy, a, n * sizeof *copy);
    sort_ints(copy, n);

    /* First pass: the highest frequency, and how many values reach it. */
    long best = 0;
    size_t winners = 0;
    for (size_t i = 0; i < n; ) {
        size_t j = i;
        while (j < n && copy[j] == copy[i])
            j++;
        long run = (long)(j - i);
        if (run > best) {
            best = run;
            winners = 1;
        } else if (run == best) {
            winners++;
        }
        i = j;
    }

    m.values = malloc(winners * sizeof *m.values);
    if (m.values == NULL) {
        free(copy);
        return m;
    }

    /* Second pass: collect them, in ascending order. */
    for (size_t i = 0; i < n; ) {
        size_t j = i;
        while (j < n && copy[j] == copy[i])
            j++;
        if ((long)(j - i) == best)
            m.values[m.count++] = copy[i];
        i = j;
    }
    m.frequency = best;

    free(copy);
    return m;
}

/* The sample variance, with Bessel's correction, which needs at least two
   values. Added beyond the required three statistics. */
static double variance(const int *a, size_t n)
{
    if (n < 2)
        return NAN;
    double mu = mean(a, n);
    double acc = 0.0;
    for (size_t i = 0; i < n; i++) {
        double d = (double)a[i] - mu;
        acc += d * d;
    }
    return acc / (double)(n - 1);
}

static int range_of(const int *a, size_t n, int *lo_out, int *hi_out)
{
    if (n == 0)
        return -1;
    int lo = a[0], hi = a[0];
    for (size_t i = 1; i < n; i++) {
        if (a[i] < lo) lo = a[i];
        if (a[i] > hi) hi = a[i];
    }
    *lo_out = lo;
    *hi_out = hi;
    return 0;
}

/* ------------------------------------------------------------------ input */

/* strtol rather than atoi, because atoi cannot report a failure: it returns
   zero both for "0" and for "banana". Returns 0 on success, -1 otherwise. */
static int parse_int(const char *s, int *out)
{
    errno = 0;
    char *end = NULL;
    long v = strtol(s, &end, 10);
    if (end == s || *end != '\0')
        return -1;                      /* not a number, or trailing junk */
    if (errno == ERANGE || v < INT_MIN || v > INT_MAX)
        return -1;                      /* outside the range of an int */
    *out = (int)v;
    return 0;
}

/* Reads whitespace-separated integers from an open stream. Returns 0 on
   success, -1 on a bad token or allocation failure, and reports the offending
   token on stderr. */
static int read_ints(FILE *in, IntVec *v)
{
    char token[64];
    while (fscanf(in, "%63s", token) == 1) {
        int x;
        if (parse_int(token, &x) != 0) {
            fprintf(stderr, "error: '%s' is not an integer\n", token);
            return -1;
        }
        if (vec_push(v, x) != 0) {
            fprintf(stderr, "error: out of memory\n");
            return -1;
        }
    }
    return 0;
}

/* ----------------------------------------------------------------- output */

static void print_ints(const int *a, size_t n)
{
    putchar('[');
    for (size_t i = 0; i < n; i++)
        printf("%s%d", i ? ", " : "", a[i]);
    putchar(']');
}

static void report(const int *a, size_t n)
{
    printf("input  n=%zu  ", n);
    print_ints(a, n);
    putchar('\n');

    if (n == 0) {
        /* Returning NaN here would be quieter but less honest: an empty list
           has no mean, and saying so is better than printing "nan". */
        printf("  the list is empty, so no statistic is defined\n");
        return;
    }

    printf("  %-8s %.4f\n", "mean", mean(a, n));
    printf("  %-8s %.4f\n", "median", median(a, n));

    Mode m = mode(a, n);
    if (m.values == NULL) {
        printf("  %-8s unavailable, allocation failed\n", "mode");
    } else {
        printf("  %-8s ", "mode");
        print_ints(m.values, m.count);
        printf("  (each appears %ld time%s", m.frequency,
               m.frequency == 1 ? "" : "s");
        if (m.count > 1)
            printf(", %zu-way tie", m.count);
        /* Every value occurring once means the list has no mode worth the
           name, which is worth saying rather than listing every element. */
        if (m.frequency == 1)
            printf(", so every value is equally common");
        printf(")\n");
    }
    free(m.values);                     /* the caller owns it */

    if (n >= 2) {
        double var = variance(a, n);
        printf("  %-8s %.4f\n", "variance", var);
        printf("  %-8s %.4f\n", "std dev", sqrt(var));
    } else {
        printf("  %-8s undefined for this input\n", "variance");
        printf("  %-8s undefined for this input\n", "std dev");
    }

    int lo, hi;
    if (range_of(a, n, &lo, &hi) == 0)
        printf("  %-8s %d to %d, spread %d\n", "range", lo, hi, hi - lo);
}

/* --------------------------------------------------------------- selftest */

static int checks_run = 0, checks_failed = 0;

static void check_double(const char *what, double got, double want)
{
    checks_run++;
    /* Both NaN counts as a pass: some statistics are genuinely undefined. */
    int ok = (isnan(got) && isnan(want)) || fabs(got - want) < 1e-9;
    if (!ok) {
        checks_failed++;
        printf("  FAIL %-28s got %.6f, wanted %.6f\n", what, got, want);
    } else {
        printf("  ok   %-28s %.4f\n", what, got);
    }
}

static void check_mode(const char *what, const int *a, size_t n,
                       const int *want, size_t want_n, long want_freq)
{
    checks_run++;
    Mode m = mode(a, n);
    int ok = m.count == want_n && m.frequency == want_freq;
    if (ok)
        for (size_t i = 0; i < want_n; i++)
            if (m.values[i] != want[i]) { ok = 0; break; }
    if (!ok) {
        checks_failed++;
        printf("  FAIL %-28s got ", what);
        print_ints(m.values, m.count);
        printf(" x%ld, wanted ", m.frequency);
        print_ints(want, want_n);
        printf(" x%ld\n", want_freq);
    } else {
        printf("  ok   %-28s ", what);
        print_ints(m.values, m.count);
        printf(" x%ld\n", m.frequency);
    }
    free(m.values);
}

static int main_selftest(void)
{
    printf("self test\n");

    int odd[] = { 5, 1, 3 };
    check_double("mean of odd length", mean(odd, 3), 3.0);
    check_double("median of odd length", median(odd, 3), 3.0);

    int even[] = { 4, 1, 3, 2 };
    check_double("median of even length", median(even, 4), 2.5);

    int neg[] = { -5, -1, -5, 12, 0, 3, -1 };
    check_double("mean with negatives", mean(neg, 7), 3.0 / 7.0);
    check_double("median with negatives", median(neg, 7), -1.0);

    int one[] = { 42 };
    check_double("mean of one value", mean(one, 1), 42.0);
    check_double("variance of one value", variance(one, 1), NAN);

    int same[] = { 8, 8, 8, 8 };
    check_double("variance when all equal", variance(same, 4), 0.0);

    int spread[] = { 2, 4, 4, 4, 5, 5, 7, 9 };
    check_double("variance, known set", variance(spread, 8), 32.0 / 7.0);

    int uni[] = { 7, 3, 9, 3, 14, 7, 3, 1, 9, 20 };
    int want_uni[] = { 3 };
    check_mode("single mode", uni, 10, want_uni, 1, 3);

    int multi[] = { 4, 4, 9, 9, 2, 7 };
    int want_multi[] = { 4, 9 };
    check_mode("two-way tie", multi, 6, want_multi, 2, 2);

    int flat[] = { 1, 2, 3 };
    int want_flat[] = { 1, 2, 3 };
    check_mode("no repeats", flat, 3, want_flat, 3, 1);

    /* The sort has to be stable about equal values and must not read out of
       bounds on a single element or an empty array. */
    int tiny[] = { 9 };
    sort_ints(tiny, 1);
    check_double("sort of one element", (double)tiny[0], 9.0);
    sort_ints(tiny, 0);                 /* must not crash */

    printf("%d checks, %d failed\n", checks_run, checks_failed);
    return checks_failed == 0 ? 0 : 1;
}

/* ------------------------------------------------------------------- main */

static void usage(const char *prog)
{
    fprintf(stderr,
            "usage: %s [integers...]\n"
            "       %s --file PATH\n"
            "       %s --stdin\n"
            "       %s --selftest\n", prog, prog, prog, prog);
}

int main(int argc, char **argv)
{
    if (argc > 1 && strcmp(argv[1], "--selftest") == 0)
        return main_selftest();

    IntVec v;
    vec_init(&v);
    int rc = 0;

    if (argc == 1) {
        /* The demonstration set, so the program does something useful when
           run with no arguments. */
        static const int demo[] = { 7, 3, 9, 3, 14, 7, 3, 1, 9, 20 };
        for (size_t i = 0; i < sizeof demo / sizeof demo[0]; i++)
            if (vec_push(&v, demo[i]) != 0) { rc = 1; goto done; }
        printf("no input given, using the built-in demonstration set\n");
    } else if (strcmp(argv[1], "--stdin") == 0) {
        if (read_ints(stdin, &v) != 0) { rc = 1; goto done; }
    } else if (strcmp(argv[1], "--file") == 0) {
        if (argc < 3) { usage(argv[0]); rc = 2; goto done; }
        FILE *in = fopen(argv[2], "r");
        if (in == NULL) {
            fprintf(stderr, "error: cannot open %s\n", argv[2]);
            rc = 1;
            goto done;
        }
        int bad = read_ints(in, &v);
        fclose(in);                     /* closed on both paths */
        if (bad != 0) { rc = 1; goto done; }
    } else if (strcmp(argv[1], "--help") == 0) {
        usage(argv[0]);
        goto done;
    } else {
        for (int i = 1; i < argc; i++) {
            int x;
            if (parse_int(argv[i], &x) != 0) {
                fprintf(stderr, "error: '%s' is not an integer\n", argv[i]);
                rc = 2;
                goto done;
            }
            if (vec_push(&v, x) != 0) { rc = 1; goto done; }
        }
    }

    report(v.data, v.len);

done:
    /* One exit path that frees, which is the discipline the language forces:
       every early return above jumps here rather than returning directly. */
    vec_free(&v);
    return rc;
}
