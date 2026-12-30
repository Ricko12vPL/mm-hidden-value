open! Core

(* Rules (NOTES.md, 2026-12-30). Prices and cash are integers, so settlement
   is exact. *)
let rounds = 10
let min_width = 1
let max_width = 8
let position_limit = 5

type quote =
  { bid : int
  ; ask : int
  }

type action =
  | Buy (* the taker buys one unit at the ask *)
  | Sell (* the taker sells one unit at the bid *)
  | Pass

(* Everything in a trade is public: both players see every quote and every
   response. [executed] is false when the trade would breach a position
   limit. *)
type trade =
  { round : int
  ; maker : int
  ; quote : quote
  ; action : action
  ; executed : bool
  }

(* What an agent is allowed to see. The engine builds it; there is no field
   that could hold the other seat's cards or the hidden cards. *)
type view =
  { seat : int
  ; cards : int array
  ; round : int
  ; positions : int array
  ; history : trade list (* oldest first *)
  }

type agent =
  { name : string
  ; quote : view -> quote
  ; respond : view -> quote -> action
  }

type result =
  { trades : trade list
  ; positions : int array
  ; cash : int array
  ; value : int
  ; pnl : int array
  }

let valid_quote q =
  let width = q.ask - q.bid in
  width >= min_width && width <= max_width
;;

let maker_of_round ~first_maker round = (first_maker + round) mod 2
let other seat = 1 - seat

(* Signed change in the taker's position. *)
let taker_units = function
  | Buy -> 1
  | Sell -> -1
  | Pass -> 0
;;

let within_limit position = abs position <= position_limit

type state =
  { positions : int array
  ; cash : int array
  ; history : trade list (* newest first while playing *)
  }

let view_for (deal : Deck.deal) (s : state) ~seat ~round =
  { seat
  ; cards = Array.copy deal.hands.(seat)
  ; round
  ; positions = Array.copy s.positions
  ; history = List.rev s.history
  }
;;

(* One round: the maker quotes, the taker responds, the trade is applied if
   both positions stay within the limit. Returns a new state. *)
let play_round (deal : Deck.deal) (agents : agent array) ~first_maker (s : state) round =
  let maker = maker_of_round ~first_maker round in
  let taker = other maker in
  let quote = agents.(maker).quote (view_for deal s ~seat:maker ~round) in
  if not (valid_quote quote)
  then
    failwithf
      "%s quoted bid %d ask %d: width must be %d to %d"
      agents.(maker).name
      quote.bid
      quote.ask
      min_width
      max_width
      ();
  let action = agents.(taker).respond (view_for deal s ~seat:taker ~round) quote in
  let units = taker_units action in
  let price =
    match action with
    | Buy -> quote.ask
    | Sell -> quote.bid
    | Pass -> 0
  in
  let positions =
    Array.mapi s.positions ~f:(fun seat p ->
      if seat = taker then p + units else p - units)
  in
  let executed =
    units <> 0 && Array.for_all positions ~f:within_limit
  in
  let trade = { round; maker; quote; action; executed } in
  if executed
  then
    { positions
    ; cash =
        Array.mapi s.cash ~f:(fun seat c ->
          if seat = taker then c - (units * price) else c + (units * price))
    ; history = trade :: s.history
    }
  else { s with history = trade :: s.history }
;;

let settle (deal : Deck.deal) (s : state) =
  let value = Deck.value deal in
  { trades = List.rev s.history
  ; positions = s.positions
  ; cash = s.cash
  ; value
  ; pnl = Array.map2_exn s.cash s.positions ~f:(fun c p -> c + (p * value))
  }
;;

let play (deal : Deck.deal) (agents : agent array) ~first_maker =
  if Array.length agents <> 2 then invalid_arg "Game.play: two agents";
  let start = { positions = [| 0; 0 |]; cash = [| 0; 0 |]; history = [] } in
  List.range 0 rounds
  |> List.fold ~init:start ~f:(play_round deal agents ~first_maker)
  |> settle deal
;;

(* A deal played twice with seats swapped: [a] first holds hand 0 and makes
   first, then holds hand 1 and [b] makes first. *)
let play_both (deal : Deck.deal) a b =
  play deal [| a; b |] ~first_maker:0, play deal [| b; a |] ~first_maker:0
;;

(* [a]'s total P&L over both games; [b]'s total is its negative. *)
let play_swapped (deal : Deck.deal) a b =
  let first, second = play_both deal a b in
  first.pnl.(0) + second.pnl.(1)
;;
