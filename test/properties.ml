open! Core
open Mm_hidden_value

(* Agents for property tests. Their choices are a deterministic function of
   what they see, drawn from a random stream seeded by the view, so a game
   is fully determined by the deal and the two agent seeds. *)
let choose_quote rng : Game.quote =
  let bid = 30 + Random.State.int rng 30 in
  { bid; ask = bid + Game.min_width + Random.State.int rng Game.max_width }
;;

let choose_action rng =
  match Random.State.int rng 3 with
  | 0 -> Game.Buy
  | 1 -> Game.Sell
  | _ -> Game.Pass
;;

let history_key (v : Game.view) =
  List.fold v.history ~init:0 ~f:(fun acc (t : Game.trade) ->
    (acc * 31) + t.quote.bid + (7 * t.quote.ask) + Game.taker_units t.action)
;;

(* Uses its own cards. *)
let card_agent seed : Game.agent =
  let rng (v : Game.view) =
    Random.State.make
      [| seed; v.round; v.seat; Array.sum (module Int) v.cards ~f:Fn.id; history_key v |]
  in
  { name = sprintf "card%d" seed
  ; quote = (fun v -> choose_quote (rng v))
  ; respond = (fun v _ -> choose_action (rng v))
  }
;;

(* Never looks at its cards. *)
let blind_agent seed : Game.agent =
  let rng (v : Game.view) = Random.State.make [| seed; v.round; v.seat; history_key v |] in
  { name = sprintf "blind%d" seed
  ; quote = (fun v -> choose_quote (rng v))
  ; respond = (fun v _ -> choose_action (rng v))
  }
;;

let game_gen = QCheck.(triple int nat_small nat_small)

let play (deal_seed, s0, s1) =
  Game.play (Deck.deal_of_seed deal_seed) [| card_agent s0; card_agent s1 |] ~first_maker:0
;;

let zero_sum =
  QCheck.Test.make ~count:2000 ~name:"zero sum: positions, cash and P&L" game_gen (fun g ->
    let r = play g in
    r.positions.(0) + r.positions.(1) = 0
    && r.cash.(0) + r.cash.(1) = 0
    && r.pnl.(0) + r.pnl.(1) = 0)
;;

(* Replays the executed trades from scratch and checks cash, positions, the
   limit after every trade, and settlement at V. *)
let settles_exactly =
  QCheck.Test.make ~count:2000 ~name:"settlement replays exactly at V" game_gen (fun g ->
    let r = play g in
    let replay =
      List.fold_until
        r.trades
        ~init:([| 0; 0 |], [| 0; 0 |])
        ~f:(fun (pos, cash) t ->
          if not t.executed
          then Continue (pos, cash)
          else (
            let taker = 1 - t.maker in
            let units, price =
              match t.action with
              | Buy -> 1, t.quote.ask
              | Sell -> -1, t.quote.bid
              | Pass -> 0, 0
            in
            let sign seat = if seat = taker then 1 else -1 in
            let pos = Array.init 2 ~f:(fun s -> pos.(s) + (sign s * units)) in
            let cash = Array.init 2 ~f:(fun s -> cash.(s) - (sign s * units * price)) in
            if Array.for_all pos ~f:(fun p -> abs p <= Game.position_limit)
            then Continue (pos, cash)
            else Stop None))
        ~finish:Option.some
    in
    match replay with
    | None -> false
    | Some (pos, cash) ->
      Array.equal Int.equal pos r.positions
      && Array.equal Int.equal cash r.cash
      && Array.for_all [| 0; 1 |] ~f:(fun s -> r.pnl.(s) = r.cash.(s) + (r.positions.(s) * r.value))
      && r.value = Deck.value (Deck.deal_of_seed (Tuple3.get1 g)))
;;

let deals_are_from_the_deck =
  QCheck.Test.make ~count:5000 ~name:"a deal is 8 cards of the deck" QCheck.int (fun seed ->
    let cards = Deck.all_cards (Deck.deal_of_seed seed) in
    Array.length cards = Deck.dealt
    && List.for_all Deck.card_values ~f:(fun v -> Array.count cards ~f:(Int.equal v) <= Deck.copies))
;;

(* Information isolation: seat 0 plays against an opponent that ignores its
   cards. Changing every card seat 0 cannot see (the other hand and the
   hidden cards) must leave everything seat 0 is shown unchanged. *)
let recording (agent : Game.agent) =
  let seen = ref [] in
  ( { agent with
      quote = (fun v -> seen := v :: !seen; agent.quote v)
    ; respond = (fun v q -> seen := v :: !seen; agent.respond v q)
    }
  , seen )
;;

let isolation =
  QCheck.Test.make
    ~count:2000
    ~name:"seat 0 sees nothing of the other hand or the hidden cards"
    QCheck.(quad int int nat_small nat_small)
    (fun (deal_seed, other_seed, s0, s1) ->
      let views_of deal =
        let agent, seen = recording (card_agent s0) in
        let (_ : Game.result) = Game.play deal [| agent; blind_agent s1 |] ~first_maker:0 in
        List.rev !seen
      in
      let deal = Deck.deal_of_seed deal_seed in
      let other = Deck.deal_of_seed other_seed in
      let altered = { other with hands = [| deal.hands.(0); other.hands.(1) |] } in
      Poly.equal (views_of deal) (views_of altered))
;;

(* With deterministic agents, swapping who is [a] and who is [b] negates the
   swapped-seat score exactly. *)
let swap_antisymmetric =
  QCheck.Test.make ~count:1000 ~name:"play_swapped a b = - play_swapped b a" game_gen
    (fun (deal_seed, s0, s1) ->
      let deal = Deck.deal_of_seed deal_seed in
      let a = card_agent s0 in
      let b = card_agent (s1 + 1000) in
      Game.play_swapped deal a b = -Game.play_swapped deal b a)
;;

let () =
  QCheck_base_runner.run_tests_main
    [ zero_sum; settles_exactly; deals_are_from_the_deck; isolation; swap_antisymmetric ]
;;
