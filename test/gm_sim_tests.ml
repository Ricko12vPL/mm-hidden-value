open! Core
open Mm_hidden_value

let%expect_test "response probabilities sum to 1 for every V" =
  let d = Gm.deal_distribution () in
  let worst =
    List.fold d ~init:0. ~f:(fun acc (v, _) ->
      let total =
        List.sum (module Float) [ Gm_sim.Buy; Sell; Pass ] ~f:(fun r ->
          Gm_sim.likelihood ~alpha:0.3 ~ask:45.8 ~bid:42.2 r v)
      in
      Float.max acc (Float.abs (total -. 1.)))
  in
  printf "max |sum - 1| = %.2e\n" worst;
  [%expect {| max |sum - 1| = 1.11e-16 |}]
;;

(* At zero-profit quotes, the maker's expected P&L on the first trade is
   zero exactly: E[ask - V | buy] P(buy) + E[V - bid | sell] P(sell). *)
let%expect_test "first-trade expected maker P&L at the predicted quotes is zero" =
  let d = Gm.deal_distribution () in
  List.iter [ 0.1; 0.3; 0.5 ] ~f:(fun alpha ->
    let ask = Gm.break_even_ask d ~alpha in
    let bid = Gm.break_even_bid d ~alpha in
    let expected =
      List.sum (module Float) d ~f:(fun (v, p) ->
        List.sum (module Float) [ Gm_sim.Buy; Sell; Pass ] ~f:(fun r ->
          p
          *. Gm_sim.likelihood ~alpha ~ask ~bid r v
          *. Gm_sim.maker_pnl r ~value:v ~ask ~bid))
    in
    printf "alpha %.1f expected P&L %.2e\n" alpha expected);
  [%expect {|
    alpha 0.1 expected P&L 7.69e-15
    alpha 0.3 expected P&L 2.28e-14
    alpha 0.5 expected P&L 5.68e-15
    |}]
;;

let%expect_test "after a buy the zero-profit quotes move up" =
  let tree = Gm_sim.quote_tree ~alpha:0.3 ~rounds:3 in
  List.iter
    [ "root", []
    ; "buy", [ Gm_sim.Buy ]
    ; "sell", [ Sell ]
    ; "buy, buy", [ Buy; Buy ]
    ; "pass, pass", [ Pass; Pass ]
    ]
    ~f:(fun (label, h) ->
      let ask, bid = Hashtbl.find_exn tree h in
      printf "%-9s ask %.4f bid %.4f\n" label ask bid);
  printf "nodes %d\n" (Hashtbl.length tree);
  [%expect {|
    root      ask 45.8260 bid 42.1740
    buy       ask 47.5822 bid 43.9744
    sell      ask 44.0256 bid 40.4178
    buy, buy  ask 49.2276 bid 45.7811
    pass, pass ask 44.0000 bid 44.0000
    nodes 13
    |}]
;;

let%expect_test "counts: one entry per arrival" =
  let counts = Gm_sim.first_trade_counts ~alpha:0.3 ~n:2_500 in
  printf
    "arrivals %d batches %d\n"
    (List.sum (module Int) counts ~f:snd)
    (List.length (List.dedup_and_sort ~compare (List.map counts ~f:(fun ((b, _, _), _) -> b))));
  [%expect {| arrivals 2500 batches 3 |}]
;;

(* Static and updating makers face the same traders; in round 0 they quote
   the same prices, so their round-0 outcomes are identical. *)
let%expect_test "sequential game: round 0 is the same for both makers" =
  let tree = Gm_sim.quote_tree ~alpha:0.3 ~rounds:3 in
  let same =
    List.for_all (List.range 0 200) ~f:(fun i ->
      let upd, sta = Gm_sim.sequential_game tree ~alpha:0.3 ~rounds:3 i in
      let u = List.hd_exn upd in
      let s = List.hd_exn sta in
      List.length upd = 3 && Float.(u.pnl = s.pnl && u.spread = s.spread))
  in
  printf "%b\n" same;
  [%expect {| true |}]
;;

(* V is 43 or 45 and the quotes are 43.5 / 44.5: an informed trader never
   passes and a noise trader never passes, so a pass has probability zero
   and gets no posterior. A buy is possible. *)
let%expect_test "update: an impossible response has no posterior" =
  let d = [ 43, 0.5; 45, 0.5 ] in
  let show r =
    match Gm_sim.update d ~alpha:0.3 ~ask:44.5 ~bid:43.5 r with
    | None -> print_endline "none"
    | Some post ->
      List.iter post ~f:(fun (v, p) -> printf "%d:%.4f " v p);
      print_endline ""
  in
  show Gm_sim.Pass;
  show Buy;
  [%expect {|
    none
    43:0.3500 45:0.6500
    |}]
;;

(* Exact check of the sequential simulation, no sampling: walk every
   history the tree can reach, with the posterior at each node. The
   updating maker's expected P&L at every node (so in every round) is zero;
   the static maker's expected P&L per round is the same in every round
   (traders are drawn afresh and V does not change), namely its round-0
   value, which is zero. *)
let%expect_test "sequential: exact expected maker P&L per round" =
  let alpha = 0.3 in
  let rounds = Game.rounds in
  let tree = Gm_sim.quote_tree ~alpha ~rounds in
  let expected d ~ask ~bid =
    List.sum (module Float) d ~f:(fun (v, p) ->
      List.sum (module Float) [ Gm_sim.Buy; Sell; Pass ] ~f:(fun r ->
        p
        *. Gm_sim.likelihood ~alpha ~ask ~bid r v
        *. Gm_sim.maker_pnl r ~value:v ~ask ~bid))
  in
  let worst = Array.create ~len:rounds 0. in
  let nodes = ref 0 in
  let rec walk history d depth =
    incr nodes;
    let ask, bid = Hashtbl.find_exn tree history in
    worst.(depth) <- Float.max worst.(depth) (Float.abs (expected d ~ask ~bid));
    if depth + 1 < rounds
    then
      List.iter [ Gm_sim.Buy; Sell; Pass ] ~f:(fun r ->
        Option.iter (Gm_sim.update d ~alpha ~ask ~bid r) ~f:(fun next ->
          walk (r :: history) next (depth + 1)))
  in
  let prior = Gm.deal_distribution () in
  walk [] prior 0;
  let static_ask, static_bid = Hashtbl.find_exn tree [] in
  printf "nodes %d, tree entries %d\n" !nodes (Hashtbl.length tree);
  printf
    "updating maker: max |expected P&L| over nodes, rounds 0-9: %.1e\n"
    (Array.fold worst ~init:0. ~f:Float.max);
  printf
    "static maker: expected P&L per round %.1e\n"
    (expected prior ~ask:static_ask ~bid:static_bid);
  [%expect {|
    nodes 22132, tree entries 22132
    updating maker: max |expected P&L| over nodes, rounds 0-9: 4.1e-14
    static maker: expected P&L per round 2.3e-14
    |}]
;;
