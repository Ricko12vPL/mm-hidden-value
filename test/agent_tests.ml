open! Core
open Mm_hidden_value

let view ?(seat = 0) ?(round = 0) ?(positions = [| 0; 0 |]) ?(history = []) cards
  : Game.view
  =
  { seat; cards; round; positions; history }
;;

let trade ~maker ~bid ~ask action : Game.trade =
  { round = 0; maker; quote = { bid; ask }; action; executed = true }
;;

let%expect_test "quote_around: halves round up" =
  List.iter
    [ 44.5, 4; 44.49, 4; 44.0, 3; 44.6, 3 ]
    ~f:(fun (center, width) ->
      let q = Agents.quote_around ~center ~width in
      printf "center %.2f width %d -> %d/%d\n" center width q.bid q.ask);
  [%expect {|
    center 44.50 width 4 -> 43/47
    center 44.49 width 4 -> 42/46
    center 44.00 width 3 -> 43/46
    center 44.60 width 3 -> 43/46
    |}]
;;

let%expect_test "respond_with: strict edge" =
  let q : Game.quote = { bid = 40; ask = 44 } in
  List.iter [ 45.; 44.; 42.; 40.; 39.; 46.5 ] ~f:(fun estimate ->
    let show = function
      | Game.Buy -> "buy"
      | Sell -> "sell"
      | Pass -> "pass"
    in
    printf
      "estimate %.1f edge 0: %s, edge 2: %s\n"
      estimate
      (show (Agents.respond_with ~estimate ~edge:0. q))
      (show (Agents.respond_with ~estimate ~edge:2. q)));
  [%expect {|
    estimate 45.0 edge 0: buy, edge 2: pass
    estimate 44.0 edge 0: pass, edge 2: pass
    estimate 42.0 edge 0: pass, edge 2: pass
    estimate 40.0 edge 0: pass, edge 2: pass
    estimate 39.0 edge 0: sell, edge 2: pass
    estimate 46.5 edge 0: buy, edge 2: buy
    |}]
;;

let model : Agents.model = { tau = 1.; sigma_q = 2. }

let%expect_test "with no history the posterior mean equals m0" =
  List.iter [ [| 1; 2; 3 |]; [| 10; 10; 9 |]; [| 5; 6; 5 |] ] ~f:(fun cards ->
    let v = view cards in
    printf "%.6f %.6f\n" (Agents.posterior_mean model v) (Agents.m0 v));
  [%expect {|
    34.918919 34.918919
    54.810811 54.810811
    43.567568 43.567568
    |}]
;;

let%expect_test "posterior: prior over S sums to 1 and has 28 sums" =
  let p = Agents.posterior model (view [| 5; 5; 5 |]) in
  printf
    "%d sums from %d to %d, total %.12f\n"
    (List.length p)
    (fst (List.hd_exn p))
    (fst (List.last_exn p))
    (List.sum (module Float) p ~f:snd);
  [%expect {| 28 sums from 3 to 30, total 1.000000000000 |}]
;;

(* Seat 0 sees the opponent (seat 1) quote high twice, then buy at our ask:
   all of it says the opponent's hand is strong, so the estimate rises.
   When the opponent quotes 40/48 (midpoint 44) and we buy, only the
   midpoint is evidence: our own response says nothing about its hand. *)
let%expect_test "posterior moves with the opponent's quotes and responses" =
  let cards = [| 5; 6; 5 |] in
  let show label history =
    printf "%s %.3f\n" label (Agents.posterior_mean model (view ~history cards))
  in
  show "none" [];
  show "high quotes" [ trade ~maker:1 ~bid:50 ~ask:54 Pass; trade ~maker:1 ~bid:51 ~ask:55 Pass ];
  show "low quotes" [ trade ~maker:1 ~bid:34 ~ask:38 Pass ];
  show "buys our ask" [ trade ~maker:0 ~bid:44 ~ask:46 Buy ];
  show "sells our bid" [ trade ~maker:0 ~bid:42 ~ask:44 Sell ];
  show "opponent quotes 40/48, we buy" [ trade ~maker:1 ~bid:40 ~ask:48 Buy ];
  [%expect {|
    none 43.568
    high quotes 51.948
    low quotes 36.264
    buys our ask 48.322
    sells our bid 38.757
    opponent quotes 40/48, we buy 43.541
    |}]
;;

let%expect_test "inventory skew lowers quotes when long" =
  let a = Tuning.bi_agent { width = 4; tau = 1.; sigma_q = 2. } 1. in
  List.iter [ -3; 0; 3 ] ~f:(fun p ->
    let q = a.quote (view ~positions:[| p; -p |] [| 5; 6; 5 |]) in
    printf "position %d -> %d/%d\n" p q.bid q.ask);
  [%expect {|
    position -3 -> 45/49
    position 0 -> 42/46
    position 3 -> 39/43
    |}]
;;

let%expect_test "bluffer mirrors its information for rounds 0-3 only" =
  let t7 = List.last_exn (Agents.sealed_definitions ()) in
  let cards = [| 10; 10; 9 |] in
  List.iter [ 0; 3; 4 ] ~f:(fun round ->
    let q = t7.quote (view ~round cards) in
    let r = t7.respond (view ~round cards) { bid = 30; ask = 31 } in
    printf
      "round %d quote %d/%d responds %s\n"
      round
      q.bid
      q.ask
      (match r with
       | Buy -> "buy"
       | Sell -> "sell"
       | Pass -> "pass"));
  [%expect {|
    round 0 quote 31/35 responds pass
    round 3 quote 31/35 responds pass
    round 4 quote 53/57 responds buy
    |}]
;;

let%expect_test "sealed set and final seeds refuse to run without UNSEAL=1" =
  let attempt name f =
    match f () with
    | exception Failure msg -> printf "%s: %s\n" name msg
    | _ -> printf "%s: ran\n" name
  in
  attempt "agents" (fun () -> ignore (Tournament.sealed_agents () : Game.agent list));
  attempt "seeds" (fun () -> ignore (Tournament.final_seeds () : int list));
  [%expect {|
    agents: the sealed agent set is sealed: set UNSEAL=1 only for the final tournament
    seeds: the final-tournament seed range is sealed: set UNSEAL=1 only for the final tournament
    |}]
;;

let%expect_test "best: highest score, first of equal scores" =
  let pick l = fst (Tuning.best l) in
  printf "%s %s\n" (pick [ "a", 1.; "b", 1.; "c", 0.5 ]) (pick [ "a", 0.; "b", 2.; "c", 2. ]);
  [%expect {| a b |}]
;;

let%expect_test "parallel_map keeps order" =
  let xs = List.range 0 37 in
  printf
    "%b\n"
    ([%equal: int list]
       (Tournament.parallel_map ~domains:4 xs ~f:(fun x -> x * x))
       (List.map xs ~f:(fun x -> x * x)));
  [%expect {| true |}]
;;

let%expect_test "play_pair is antisymmetric and the same on any number of domains" =
  let b = Tuning.b_agent { width = 4; tau = 1.; sigma_q = 2. } in
  let f = Agents.fixed () in
  let seeds = List.range 0 40 in
  let pnl xs = List.map xs ~f:(fun (o : Tournament.outcome) -> o.pnl) in
  let ab = Tournament.play_pair ~domains:3 b f seeds in
  let ba = Tournament.play_pair ~domains:1 f b seeds in
  printf
    "antisymmetric %b, trades equal %b\n"
    ([%equal: int list] (pnl ab) (List.map (pnl ba) ~f:Int.neg))
    ([%equal: int list]
       (List.map ab ~f:(fun o -> o.trades))
       (List.map ba ~f:(fun o -> o.trades)));
  printf "score of B on 40 tuning seeds is finite: %b\n"
    (Float.is_finite (Tuning.score ~domains:2 b seeds));
  [%expect {|
    antisymmetric true, trades equal true
    score of B on 40 tuning seeds is finite: true
    |}]
;;

(* Section 9, item 2: sealed agents may be checked on hand-made views
   only. Every quote must be a legal width and every response defined. *)
let%expect_test "sealed agents quote legal widths on hand-made views" =
  let views =
    List.concat_map
      [ [| 1; 1; 2 |]; [| 5; 6; 5 |]; [| 10; 10; 9 |] ]
      ~f:(fun cards ->
        List.map [ 0; 5; 9 ] ~f:(fun round ->
          view
            ~round
            ~positions:[| round - 4; 4 - round |]
            ~history:[ trade ~maker:1 ~bid:50 ~ask:54 Pass; trade ~maker:0 ~bid:40 ~ask:44 Sell ]
            cards))
  in
  List.iter (Agents.sealed_definitions ()) ~f:(fun a ->
    let quotes = List.map views ~f:a.quote in
    let responses = List.map views ~f:(fun v -> a.respond v { bid = 43; ask = 45 }) in
    printf
      "%s legal %b responses %d\n"
      a.name
      (List.for_all quotes ~f:Game.valid_quote)
      (List.length responses));
  [%expect {|
    T1 legal true responses 9
    T2 legal true responses 9
    T3 legal true responses 9
    T4 legal true responses 9
    T5 legal true responses 9
    T6 legal true responses 9
    T7 legal true responses 9
    |}]
;;

(* The worked example in the README: F holds 1, 2, 3; B (tuned) holds
   10, 10, 9; the hidden cards are 7 and 7, so V = 49. F makes first. *)
let%expect_test "worked example: F against tuned B" =
  let deal = Deck.of_cards [| 1; 2; 3; 10; 10; 9; 7; 7 |] in
  let b = Tuning.b_agent { width = 6; tau = 2.; sigma_q = 1. } in
  let r = Game.play deal [| Agents.fixed (); b |] ~first_maker:0 in
  List.iter r.trades ~f:(fun t ->
    printf
      "round %d %s quotes %d/%d, %s %s\n"
      t.round
      (if t.maker = 0 then "F" else "B")
      t.quote.bid
      t.quote.ask
      (if t.maker = 0 then "B" else "F")
      (match t.action, t.executed with
       | Buy, true -> "buys"
       | Sell, true -> "sells"
       | Pass, _ -> "passes"
       | _, false -> "is blocked by the limit"));
  printf "V %d, F position %d, F P&L %d\n" r.value r.positions.(0) r.pnl.(0);
  [%expect {|
    round 0 F quotes 33/37, B buys
    round 1 B quotes 44/50, F sells
    round 2 F quotes 33/37, B buys
    round 3 B quotes 43/49, F sells
    round 4 F quotes 33/37, B buys
    round 5 B quotes 43/49, F is blocked by the limit
    round 6 F quotes 33/37, B is blocked by the limit
    round 7 B quotes 43/49, F is blocked by the limit
    round 8 F quotes 33/37, B is blocked by the limit
    round 9 B quotes 43/49, F is blocked by the limit
    V 49, F position -5, F P&L -47
    |}]
;;
