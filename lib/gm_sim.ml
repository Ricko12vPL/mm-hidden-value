open! Core

(* Simulations of the two-type game (PROTOCOL.md section 3). *)

let first_trade_seed_base = 2_000_000_000
let sequential_seed_base = 3_000_000_000
let batch_size = 1_000

type kind =
  | Informed
  | Noise_buy
  | Noise_sell

let kind_name = function
  | Informed -> "informed"
  | Noise_buy -> "noise_buy"
  | Noise_sell -> "noise_sell"
;;

(* One trader draw: a uniform for the type and a coin for the noise
   direction, from a stream separate from the deal's. *)
let draw_kind rng ~alpha =
  let u = Random.State.float rng 1. in
  let buys = Random.State.bool rng in
  if Float.(u < alpha) then Informed else if buys then Noise_buy else Noise_sell
;;

(* --- First trade --------------------------------------------------------- *)

(* Arrival i: V from deal seed base + i, the trader from stream (seed, 1).
   The same arrivals serve every alpha and every half-spread. Returns, per
   batch of 1,000 arrivals, the count of each (kind, V); the maker's P&L
   for any quotes follows from these counts (done in the Python analysis). *)
let first_trade_counts ~alpha ~n =
  List.init n ~f:(fun i ->
    let seed = first_trade_seed_base + i in
    let value = Deck.value (Deck.deal_of_seed seed) in
    let kind = draw_kind (Random.State.make [| seed; 1 |]) ~alpha in
    (i / batch_size, kind_name kind, value), 1)
  |> Map.Poly.of_alist_reduce ~f:( + )
  |> Map.Poly.to_alist
;;

(* --- Sequential trading -------------------------------------------------- *)

type response =
  | Buy
  | Sell
  | Pass

let respond kind ~value ~ask ~bid =
  match kind with
  | Noise_buy -> Buy
  | Noise_sell -> Sell
  | Informed ->
    if Float.(of_int value > ask) then Buy else if Float.(of_int value < bid) then Sell else Pass
;;

(* P(response | V) for quotes (ask, bid). *)
let likelihood ~alpha ~ask ~bid response value =
  let v = Float.of_int value in
  let informed =
    match response with
    | Buy -> Float.(v > ask)
    | Sell -> Float.(v < bid)
    | Pass -> Float.(v >= bid && v <= ask)
  in
  let noise =
    match response with
    | Buy | Sell -> (1. -. alpha) /. 2.
    | Pass -> 0.
  in
  (if informed then alpha else 0.) +. noise
;;

(* Posterior after [response]; None if the response has probability zero
   under [d] (e.g. a pass when no value in the support lies between bid and
   ask). Such a history never occurs, so it gets no quotes. Values whose
   probability drops to zero are kept with probability zero. *)
let update (d : Gm.distribution) ~alpha ~ask ~bid response : Gm.distribution option =
  let w = List.map d ~f:(fun (v, p) -> v, p *. likelihood ~alpha ~ask ~bid response v) in
  let z = List.sum (module Float) w ~f:snd in
  if Float.(z = 0.) then None else Some (List.map w ~f:(fun (v, p) -> v, p /. z))
;;

(* Zero-profit quotes for every history of responses up to [rounds - 1]
   responses, computed once. Key: responses so far, newest first. *)
let quote_tree ~alpha ~rounds =
  let table = Hashtbl.Poly.create () in
  let rec fill history d depth =
    let ask = Gm.break_even_ask d ~alpha in
    let bid = Gm.break_even_bid d ~alpha in
    Hashtbl.set table ~key:history ~data:(ask, bid);
    if depth + 1 < rounds
    then
      List.iter [ Buy; Sell; Pass ] ~f:(fun r ->
        Option.iter (update d ~alpha ~ask ~bid r) ~f:(fun next ->
          fill (r :: history) next (depth + 1)))
  in
  fill [] (Gm.deal_distribution ()) 0;
  table
;;

type round_outcome =
  { pnl : float
  ; spread : float
  }

let maker_pnl response ~value ~ask ~bid =
  match response with
  | Buy -> ask -. Float.of_int value
  | Sell -> Float.of_int value -. bid
  | Pass -> 0.
;;

(* Game i: V from deal seed base + i, traders from stream (seed, 1). The
   updating maker quotes from the tree; the static maker keeps the round-0
   quotes. Both face the same trader draws. *)
let sequential_game tree ~alpha ~rounds i =
  let seed = sequential_seed_base + i in
  let value = Deck.value (Deck.deal_of_seed seed) in
  let rng = Random.State.make [| seed; 1 |] in
  let kinds = List.init rounds ~f:(fun _ -> draw_kind rng ~alpha) in
  let static_ask, static_bid = Hashtbl.find_exn tree [] in
  let _, updating, static =
    List.fold kinds ~init:([], [], []) ~f:(fun (history, upd, sta) kind ->
      let ask, bid = Hashtbl.find_exn tree history in
      let r = respond kind ~value ~ask ~bid in
      let rs = respond kind ~value ~ask:static_ask ~bid:static_bid in
      ( r :: history
      , { pnl = maker_pnl r ~value ~ask ~bid; spread = ask -. bid } :: upd
      , { pnl = maker_pnl rs ~value ~ask:static_ask ~bid:static_bid
        ; spread = static_ask -. static_bid
        }
        :: sta ))
  in
  List.rev updating, List.rev static
;;
