open! Core

(* Glosten-Milgrom zero-profit quotes for a discrete hidden value.

   The two-type version of the game: a market maker who has seen no cards
   faces one trader per round. With probability [alpha] the trader is
   informed (knows V; buys if V > ask, sells if V < bid, else passes). With
   probability [1 - alpha] the trader is noise (buys or sells with
   probability 1/2 each). The zero-profit ask satisfies ask = E[V | buy at
   ask], the zero-profit bid satisfies bid = E[V | sell at bid]. In the
   binary textbook case (V_L or V_H with probability 1/2) this gives
   spread = alpha * (V_H - V_L); a test checks that. *)

type distribution = (int * float) list (* (value, probability) *)

(* Exact distribution of V, the sum of [Deck.dealt] cards drawn without
   replacement from the full deck. *)
let deal_distribution () : distribution =
  let sums = Deck.subset_sums ~counts:(Deck.counts_without [||]) ~draw:Deck.dealt in
  let total = Deck.choose Deck.size Deck.dealt in
  assert (List.sum (module Int) sums ~f:snd = total);
  List.map sums ~f:(fun (v, n) -> v, Float.of_int n /. Float.of_int total)
;;

let mean (d : distribution) =
  List.sum (module Float) d ~f:(fun (v, p) -> Float.of_int v *. p)
;;

(* E[V | the trader buys at [ask]]: Bayes' rule with
   P(buy | V) = alpha * [V > ask] + (1 - alpha) / 2. *)
let value_given_buy (d : distribution) ~alpha ~ask =
  let p_buy v = (alpha *. if Float.(of_int v > ask) then 1. else 0.) +. ((1. -. alpha) /. 2.) in
  let num = List.sum (module Float) d ~f:(fun (v, p) -> p *. p_buy v *. Float.of_int v) in
  let den = List.sum (module Float) d ~f:(fun (v, p) -> p *. p_buy v) in
  num /. den
;;

(* E[V | the trader sells at [bid]], with
   P(sell | V) = alpha * [V < bid] + (1 - alpha) / 2. *)
let value_given_sell (d : distribution) ~alpha ~bid =
  let p_sell v = (alpha *. if Float.(of_int v < bid) then 1. else 0.) +. ((1. -. alpha) /. 2.) in
  let num = List.sum (module Float) d ~f:(fun (v, p) -> p *. p_sell v *. Float.of_int v) in
  let den = List.sum (module Float) d ~f:(fun (v, p) -> p *. p_sell v) in
  num /. den
;;

(* Bisection for the price x in [lo, hi] where [gap x] changes sign from
   positive to negative. If the gap is exactly zero at an end, that end is
   the answer: this happens when the posterior puts all its mass on one
   value (e.g. after two passes in the sequential game), and the zero-profit
   quote is then that value. "Exactly zero" allows for rounding: the gap
   at the mean of a one-point posterior can come out as -7e-15. *)
let zero_tolerance = 1e-9

let bisect ~gap ~lo ~hi =
  if Float.(abs (gap lo) <= zero_tolerance)
  then lo
  else if Float.(abs (gap hi) <= zero_tolerance)
  then hi
  else if Float.(gap lo < 0. || gap hi > 0.)
  then failwith "Gm.bisect: no sign change"
  else (
  let rec go lo hi n =
    if n = 0
    then (lo +. hi) /. 2.
    else (
      let mid = (lo +. hi) /. 2. in
      if Float.(gap mid > 0.) then go mid hi (n - 1) else go lo mid (n - 1))
  in
  go lo hi 200)
;;

let min_value (d : distribution) = Float.of_int (fst (List.hd_exn d))
let max_value (d : distribution) = Float.of_int (fst (List.last_exn d))

let break_even_ask d ~alpha =
  bisect ~gap:(fun a -> value_given_buy d ~alpha ~ask:a -. a) ~lo:(mean d) ~hi:(max_value d)
;;

let break_even_bid d ~alpha =
  bisect ~gap:(fun b -> value_given_sell d ~alpha ~bid:b -. b) ~lo:(min_value d) ~hi:(mean d)
;;

let break_even_spread d ~alpha = break_even_ask d ~alpha -. break_even_bid d ~alpha
