open! Core

(* The deck: card values 1 to 10, four copies of each, 40 cards. *)
let card_values = List.range 1 11
let copies = 4
let cards = List.concat_map card_values ~f:(fun v -> List.init copies ~f:(fun _ -> v))
let size = List.length cards
let total = List.sum (module Int) cards ~f:Fn.id

(* A deal uses 8 cards: 3 for seat 0, 3 for seat 1, 2 seen by nobody. *)
let hand_size = 3
let hidden_size = 2
let dealt = (2 * hand_size) + hidden_size

type deal =
  { hands : int array array
  ; hidden : int array
  }

let of_cards (dealt_cards : int array) =
  if Array.length dealt_cards <> dealt
  then invalid_arg "Deck.of_cards: wrong number of cards";
  { hands =
      [| Array.sub dealt_cards ~pos:0 ~len:hand_size
       ; Array.sub dealt_cards ~pos:hand_size ~len:hand_size
      |]
  ; hidden = Array.sub dealt_cards ~pos:(2 * hand_size) ~len:hidden_size
  }
;;

let all_cards d = Array.concat [ d.hands.(0); d.hands.(1); d.hidden ]
let value d = Array.sum (module Int) (all_cards d) ~f:Fn.id

(* Partial Fisher-Yates shuffle: the first [dealt] positions of a shuffled
   copy of the deck. Only [rng] decides the deal. *)
let deal rng =
  let deck = Array.of_list cards in
  for i = 0 to dealt - 1 do
    let j = i + Random.State.int rng (size - i) in
    Array.swap deck i j
  done;
  of_cards (Array.sub deck ~pos:0 ~len:dealt)
;;

(* The deal for seed [seed]. Each deal has its own random stream, so the
   deal for a seed never depends on what was dealt or played before. *)
let deal_of_seed seed = deal (Random.State.make [| seed |])

(* Expected value of V for a player who has seen [seen] (cards whose values
   are known), before any trading: the unseen cards are a uniform draw
   without replacement from the rest of the deck. *)
let mean_given_seen (seen : int array) =
  let seen_sum = Array.sum (module Int) seen ~f:Fn.id in
  let unseen_in_deal = dealt - Array.length seen in
  let unseen_in_deck = size - Array.length seen in
  Float.of_int seen_sum
  +. (Float.of_int unseen_in_deal *. Float.of_int (total - seen_sum)
      /. Float.of_int unseen_in_deck)
;;
