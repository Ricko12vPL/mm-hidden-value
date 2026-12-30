open! Core

(* Seed ranges of PROTOCOL.md section 5. *)
let tuning_seeds = List.range 0 20_000
let pilot_seeds = List.range 500_000 502_000
let final_seed_base = 1_000_000_000

(* N from the pilot, PROTOCOL.md section 9, item 12. *)
let final_deals = 50_000

(* Final-tournament seeds and sealed agents need UNSEAL=1 (section 5). *)
let unsealed () = Option.equal String.equal (Sys.getenv "UNSEAL") (Some "1")

let require_unsealed what =
  if not (unsealed ())
  then failwithf "%s is sealed: set UNSEAL=1 only for the final tournament" what ()
;;

let final_seeds () =
  require_unsealed "the final-tournament seed range";
  List.init final_deals ~f:(fun i -> final_seed_base + i)
;;

let sealed_agents () =
  require_unsealed "the sealed agent set";
  Agents.sealed_definitions ()
;;

(* One deal between [a] and [b], seats swapped: [a]'s P&L and the number of
   executed trades over both games. *)
type outcome =
  { seed : int
  ; pnl : int
  ; trades : int
  }

let executed (r : Game.result) = List.count r.trades ~f:(fun t -> t.executed)

let play_deal (a : Game.agent) (b : Game.agent) seed =
  let first, second = Game.play_both (Deck.deal_of_seed seed) a b in
  { seed; pnl = first.pnl.(0) + second.pnl.(1); trades = executed first + executed second }
;;

(* Splits [xs] into [k] interleaved chunks, maps each chunk on its own
   domain and restores the original order. Agents are pure, so the result
   does not depend on [k]. *)
let parallel_map ?(domains = 16) xs ~f =
  let indexed = List.mapi xs ~f:(fun i x -> i, x) in
  let chunk j = List.filter indexed ~f:(fun (i, _) -> i % domains = j) in
  List.init domains ~f:(fun j ->
    let part = chunk j in
    Domain.spawn (fun () -> List.map part ~f:(fun (i, x) -> i, f x)))
  |> List.concat_map ~f:Domain.join
  |> List.sort ~compare:(fun (i, _) (j, _) -> Int.compare i j)
  |> List.map ~f:snd
;;

let play_pair ?domains a b seeds = parallel_map ?domains seeds ~f:(play_deal a b)

let mean_pnl outcomes =
  Float.of_int (List.sum (module Int) outcomes ~f:(fun o -> o.pnl))
  /. Float.of_int (List.length outcomes)
;;
