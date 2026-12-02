(* statistics.ml

   Mean, median and mode for a list of integers, written functionally.

   The assignment asks for immutable data, higher-order functions and no
   mutable state, so there is no ref, no array, no mutable record field and no
   loop anywhere below. Everything is a list transformed into another list or
   folded into a value, which is the contrast this repository is built around:
   the C version mutates a block of memory in place, and this version never
   mutates anything at all.

   A statistic that is not defined for the input is an option rather than a
   sentinel value. The empty list has no mean, and [None] says so in the type,
   where C had to return NaN and Python has to raise.

   Build: ocamlfind ocamlopt -package str statistics.ml  (not needed, see below)
          ocamlopt -o statistics statistics.ml
   Usage: ./statistics                  the built-in demonstration set
          ./statistics 7 3 9 3 14       integers given as arguments
          ./statistics --file nums.txt  whitespace-separated integers
          cat nums.txt | ./statistics --stdin
          ./statistics --selftest       the checks in selftest below           *)

(* ------------------------------------------------------------ statistics *)

(* Every function takes a list and returns an option. The list is never
   modified, only read, and the sorted versions below are new lists. *)

let mean (xs : int list) : float option =
  match xs with
  | [] -> None
  | _ ->
    (* One fold carries both the running sum and the running count, so the
       list is traversed once rather than twice. The accumulator is a tuple,
       which is the functional stand-in for two mutable counters. *)
    let sum, n =
      List.fold_left (fun (s, k) x -> (s + x, k + 1)) (0, 0) xs
    in
    Some (float_of_int sum /. float_of_int n)

let median (xs : int list) : float option =
  match xs with
  | [] -> None
  | _ ->
    let sorted = List.sort compare xs in
    let n = List.length sorted in
    let mid = n / 2 in
    if n mod 2 = 1 then
      Some (float_of_int (List.nth sorted mid))
    else
      (* Both middle values, averaged. List.nth is linear, so this is the one
         place where the functional version does measurably more work than the
         C version's constant-time index. *)
      let a = List.nth sorted (mid - 1) and b = List.nth sorted mid in
      Some (float_of_int (a + b) /. 2.0)

(* Counting without a hash table and without mutation: sort, group the equal
   runs into lists, and the length of each group is its frequency. group is a
   fold that either extends the current run or starts a new one. *)
let group_runs (sorted : int list) : int list list =
  let step acc x =
    match acc with
    | (y :: _ as run) :: rest when y = x -> (x :: run) :: rest
    | _ -> [ x ] :: acc
  in
  List.rev (List.fold_left step [] sorted)

let frequencies (xs : int list) : (int * int) list =
  xs
  |> List.sort compare
  |> group_runs
  |> List.map (fun run -> (List.hd run, List.length run))

(* The mode is every value tied for the highest frequency, so it is a list.
   Returning the frequency alongside it lets the caller say whether the list
   really has a mode or whether every value simply occurs once. *)
let mode (xs : int list) : (int list * int) option =
  match frequencies xs with
  | [] -> None
  | freqs ->
    let best = List.fold_left (fun m (_, f) -> max m f) 0 freqs in
    let winners =
      freqs |> List.filter (fun (_, f) -> f = best) |> List.map fst
    in
    Some (winners, best)

(* The sample variance, with Bessel's correction. Beyond the three required
   statistics, and it reuses mean rather than recomputing the average. *)
let variance (xs : int list) : float option =
  match xs with
  | [] | [ _ ] -> None
  | _ ->
    (match mean xs with
     | None -> None
     | Some mu ->
       let n = List.length xs in
       let acc =
         List.fold_left
           (fun s x ->
              let d = float_of_int x -. mu in
              s +. (d *. d))
           0.0 xs
       in
       Some (acc /. float_of_int (n - 1)))

let std_dev (xs : int list) : float option =
  Option.map sqrt (variance xs)

let range_of (xs : int list) : (int * int) option =
  match xs with
  | [] -> None
  | first :: rest ->
    Some
      (List.fold_left
         (fun (lo, hi) x -> (min lo x, max hi x))
         (first, first) rest)

(* ----------------------------------------------------------------- input *)

(* Splitting on whitespace without the Str library, so the program builds with
   nothing but the compiler. A fold over the characters accumulates the
   current token and the tokens found so far. *)
let split_whitespace (s : string) : string list =
  let is_space c = c = ' ' || c = '\t' || c = '\n' || c = '\r' in
  let finish (tokens, current) =
    if current = [] then tokens
    else String.init (List.length current)
           (fun i -> List.nth (List.rev current) i)
         :: tokens
  in
  let tokens, current =
    String.fold_left
      (fun (tokens, current) c ->
         if is_space c then (finish (tokens, current), [])
         else (tokens, c :: current))
      ([], []) s
  in
  List.rev (finish (tokens, current))

(* Parsing that reports its failure in the type rather than by raising, which
   is the same choice the statistics above make. *)
let parse_int (s : string) : (int, string) result =
  match int_of_string_opt s with
  | Some v -> Ok v
  | None -> Error (Printf.sprintf "'%s' is not an integer" s)

(* Turns a list of tokens into a list of integers, stopping at the first bad
   one. A fold that carries a result, so one bad token short-circuits the
   rest without an exception and without a mutable flag. *)
let parse_all (tokens : string list) : (int list, string) result =
  let step acc token =
    match acc with
    | Error _ as e -> e
    | Ok xs -> (match parse_int token with
        | Ok v -> Ok (v :: xs)
        | Error e -> Error e)
  in
  Result.map List.rev (List.fold_left step (Ok []) tokens)

let read_all_stdin () : string =
  let buf = Buffer.create 1024 in
  (* This loop is the one unavoidably effectful part of the program: reading a
     stream is input and output, not computation. It is kept to four lines and
     everything downstream of it is pure. *)
  (try
     while true do
       Buffer.add_channel buf stdin 1
     done
   with End_of_file -> ());
  Buffer.contents buf

let read_file (path : string) : (string, string) result =
  match open_in_bin path with
  | exception Sys_error _ -> Error (Printf.sprintf "cannot open %s" path)
  | ic ->
    let n = in_channel_length ic in
    let s = really_input_string ic n in
    close_in ic;
    Ok s

(* ---------------------------------------------------------------- output *)

let string_of_ints (xs : int list) : string =
  "[" ^ String.concat ", " (List.map string_of_int xs) ^ "]"

let show_float (label : string) (v : float option) : string =
  match v with
  | Some f -> Printf.sprintf "  %-8s %.4f" label f
  | None -> Printf.sprintf "  %-8s undefined for this input" label

let report (xs : int list) : unit =
  Printf.printf "input  n=%d  %s\n" (List.length xs) (string_of_ints xs);
  match xs with
  | [] -> print_endline "  the list is empty, so no statistic is defined"
  | _ ->
    print_endline (show_float "mean" (mean xs));
    print_endline (show_float "median" (median xs));
    (match mode xs with
     | None -> ()
     | Some (winners, freq) ->
       Printf.printf "  %-8s %s  (each appears %d time%s%s%s)\n" "mode"
         (string_of_ints winners) freq
         (if freq = 1 then "" else "s")
         (if List.length winners > 1 then
            Printf.sprintf ", %d-way tie" (List.length winners)
          else "")
         (if freq = 1 then ", so every value is equally common" else ""));
    print_endline (show_float "variance" (variance xs));
    print_endline (show_float "std dev" (std_dev xs));
    (match range_of xs with
     | None -> ()
     | Some (lo, hi) ->
       Printf.printf "  %-8s %d to %d, spread %d\n" "range" lo hi (hi - lo))

(* -------------------------------------------------------------- selftest *)

(* A tiny harness, written as a fold over a list of cases so that the tests
   are data rather than a sequence of statements. *)
type case = { name : string; got : string; want : string }

let case_f name got want =
  let show = function
    | None -> "undefined"
    | Some f -> Printf.sprintf "%.6f" f
  in
  { name; got = show got; want = show want }

let case_m name got want =
  let show = function
    | None -> "none"
    | Some (xs, f) -> Printf.sprintf "%s x%d" (string_of_ints xs) f
  in
  { name; got = show got; want = show want }

let selftest () : int =
  print_endline "self test";
  let cases =
    [ case_f "mean of odd length" (mean [ 5; 1; 3 ]) (Some 3.0);
      case_f "median of odd length" (median [ 5; 1; 3 ]) (Some 3.0);
      case_f "median of even length" (median [ 4; 1; 3; 2 ]) (Some 2.5);
      case_f "mean with negatives"
        (mean [ -5; -1; -5; 12; 0; 3; -1 ]) (Some (3.0 /. 7.0));
      case_f "median with negatives"
        (median [ -5; -1; -5; 12; 0; 3; -1 ]) (Some (-1.0));
      case_f "mean of one value" (mean [ 42 ]) (Some 42.0);
      case_f "mean of empty list" (mean []) None;
      case_f "median of empty list" (median []) None;
      case_f "variance of one value" (variance [ 42 ]) None;
      case_f "variance when all equal" (variance [ 8; 8; 8; 8 ]) (Some 0.0);
      case_f "variance, known set"
        (variance [ 2; 4; 4; 4; 5; 5; 7; 9 ]) (Some (32.0 /. 7.0));
      case_m "single mode"
        (mode [ 7; 3; 9; 3; 14; 7; 3; 1; 9; 20 ]) (Some ([ 3 ], 3));
      case_m "two-way tie" (mode [ 4; 4; 9; 9; 2; 7 ]) (Some ([ 4; 9 ], 2));
      case_m "no repeats" (mode [ 1; 2; 3 ]) (Some ([ 1; 2; 3 ], 1));
      case_m "mode of empty list" (mode []) None;
      { name = "grouping runs";
        got = string_of_int (List.length (group_runs [ 1; 1; 2; 3; 3; 3 ]));
        want = "3" };
      { name = "splitting whitespace";
        got = String.concat "|" (split_whitespace "  7\t3\n 9  ");
        want = "7|3|9" };
      { name = "parsing rejects junk";
        got = (match parse_all [ "1"; "banana" ] with
            | Ok _ -> "accepted"
            | Error _ -> "rejected");
        want = "rejected" } ]
  in
  let failed =
    List.fold_left
      (fun failed c ->
         if c.got = c.want then begin
           Printf.printf "  ok   %-28s %s\n" c.name c.got;
           failed
         end else begin
           Printf.printf "  FAIL %-28s got %s, wanted %s\n" c.name c.got c.want;
           failed + 1
         end)
      0 cases
  in
  Printf.printf "%d checks, %d failed\n" (List.length cases) failed;
  if failed = 0 then 0 else 1

(* ------------------------------------------------------------------ main *)

let demo = [ 7; 3; 9; 3; 14; 7; 3; 1; 9; 20 ]

let usage () =
  prerr_endline
    "usage: statistics [integers...]\n\
    \       statistics --file PATH\n\
    \       statistics --stdin\n\
    \       statistics --selftest"

let run_with (source : (int list, string) result) : int =
  match source with
  | Ok xs -> report xs; 0
  | Error msg -> Printf.eprintf "error: %s\n" msg; 1

let () =
  let args = List.tl (Array.to_list Sys.argv) in
  let code =
    match args with
    | [] ->
      print_endline "no input given, using the built-in demonstration set";
      report demo;
      0
    | [ "--selftest" ] -> selftest ()
    | [ "--help" ] -> usage (); 0
    | [ "--stdin" ] -> run_with (parse_all (split_whitespace (read_all_stdin ())))
    | [ "--file"; path ] ->
      (match read_file path with
       | Error msg -> Printf.eprintf "error: %s\n" msg; 1
       | Ok text -> run_with (parse_all (split_whitespace text)))
    | "--file" :: _ -> usage (); 2
    | tokens -> (match parse_all tokens with
        | Ok xs -> report xs; 0
        | Error msg -> Printf.eprintf "error: %s\n" msg; 2)
  in
  exit code
