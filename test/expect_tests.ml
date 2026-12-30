open! Core
open Mm_hidden_value

let deal = Deck.of_cards [| 10; 9; 8; 1; 2; 3; 5; 6 |]

let scripted name ~bid ~ask ~response : Game.agent =
  { name; quote = (fun _ -> { Game.bid; ask }); respond = (fun _ _ -> response) }
;;

let print_result (r : Game.result) =
  List.iter r.trades ~f:(fun t ->
    printf
      "round %d maker %d quote %d/%d %s%s\n"
      t.round
      t.maker
      t.quote.bid
      t.quote.ask
      (match t.action with
       | Buy -> "buy"
       | Sell -> "sell"
       | Pass -> "pass")
      (if t.executed then "" else " (blocked)"));
  printf
    "V %d positions %d %d cash %d %d pnl %d %d\n"
    r.value
    r.positions.(0)
    r.positions.(1)
    r.cash.(0)
    r.cash.(1)
    r.pnl.(0)
    r.pnl.(1)
;;

(* Seat 0 always quotes 40/44 and buys whenever it is the taker; seat 1
   always quotes 46/50 and sells whenever it is the taker. So seat 0 buys
   every round until the position limit blocks it. *)
let%expect_test "scripted game: the limit blocks the sixth buy, P&L settles at V" =
  let a = scripted "a" ~bid:40 ~ask:44 ~response:Game.Buy in
  let b = scripted "b" ~bid:46 ~ask:50 ~response:Game.Sell in
  print_result (Game.play deal [| a; b |] ~first_maker:1);
  [%expect {|
    round 0 maker 1 quote 46/50 buy
    round 1 maker 0 quote 40/44 sell
    round 2 maker 1 quote 46/50 buy
    round 3 maker 0 quote 40/44 sell
    round 4 maker 1 quote 46/50 buy
    round 5 maker 0 quote 40/44 sell (blocked)
    round 6 maker 1 quote 46/50 buy (blocked)
    round 7 maker 0 quote 40/44 sell (blocked)
    round 8 maker 1 quote 46/50 buy (blocked)
    round 9 maker 0 quote 40/44 sell (blocked)
    V 44 positions 5 -5 cash -230 230 pnl -10 10
    |}]
;;

let%expect_test "invalid quote width is an error" =
  let wide = scripted "wide" ~bid:40 ~ask:49 ~response:Game.Pass in
  let b = scripted "b" ~bid:46 ~ask:50 ~response:Game.Pass in
  (match Game.play deal [| wide; b |] ~first_maker:0 with
   | exception Failure msg -> print_endline msg
   | _ -> print_endline "no error");
  [%expect {| wide quoted bid 40 ask 49: width must be 1 to 8 |}]
;;

let%expect_test "distribution of V: exact moments" =
  let d = Gm.deal_distribution () in
  let total = List.sum (module Float) d ~f:snd in
  let m = Gm.mean d in
  let var = List.sum (module Float) d ~f:(fun (v, p) -> p *. ((Float.of_int v -. m) ** 2.)) in
  printf "total %.12f mean %.6f variance %.6f\n" total m var;
  printf "range %d to %d\n" (fst (List.hd_exn d)) (fst (List.last_exn d));
  [%expect {|
    total 1.000000000000 mean 44.000000 variance 54.153846
    range 12 to 76
    |}]
;;

let%expect_test "binary textbook case: spread = alpha * (V_H - V_L)" =
  let d = [ 0, 0.5; 100, 0.5 ] in
  List.iter [ 0.1; 0.3; 0.5 ] ~f:(fun alpha ->
    printf "alpha %.1f spread %.6f\n" alpha (Gm.break_even_spread d ~alpha));
  [%expect {|
    alpha 0.1 spread 10.000000
    alpha 0.3 spread 30.000000
    alpha 0.5 spread 50.000000
    |}]
;;

let%expect_test "mean of V before any card is seen, and after three" =
  printf "%.6f %.6f\n" (Deck.mean_given_seen [||]) (Deck.mean_given_seen [| 10; 10; 10 |]);
  [%expect {| 44.000000 55.675676 |}]
;;

(* [a] buys when its hand sum is above 15 and sells otherwise; [b] always
   quotes 38/42 and passes. Hand 0 sums to 27, hand 1 to 6, V = 44.
   Game 1: [a] holds hand 0 and buys 5 at 42 (+10).
   Game 2: [a] holds hand 1 and sells 5 at 38 (-30). Total -20. If the
   second game did not swap seats, [a] would buy again and score +20. *)
let%expect_test "play_swapped gives each agent both hands" =
  let deal = Deck.of_cards [| 10; 9; 8; 1; 2; 3; 5; 6 |] in
  let a : Game.agent =
    { name = "a"
    ; quote = (fun _ -> { Game.bid = 40; ask = 44 })
    ; respond =
        (fun v _ ->
          if Array.sum (module Int) v.cards ~f:Fn.id > 15 then Game.Buy else Game.Sell)
    }
  in
  let b = scripted "b" ~bid:38 ~ask:42 ~response:Game.Pass in
  printf "%d\n" (Game.play_swapped deal a b);
  [%expect {| -20 |}]
;;
