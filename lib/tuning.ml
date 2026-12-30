open! Core

(* Tuning of PROTOCOL.md section 4, on the tuning seeds only. The score of
   a candidate is its mean P&L per deal against F and against S, averaged
   over the two opponents. *)

let pool () = [ Agents.fixed (); Agents.sniper () ]

let score ?domains (candidate : Game.agent) seeds =
  List.map (pool ()) ~f:(fun opponent ->
    Tournament.mean_pnl (Tournament.play_pair ?domains candidate opponent seeds))
  |> List.sum (module Float) ~f:Fn.id
  |> fun total -> total /. Float.of_int (List.length (pool ()))
;;

type b_params =
  { width : int
  ; tau : float
  ; sigma_q : float
  }

let b_grid =
  List.concat_map [ 2; 4; 6 ] ~f:(fun width ->
    List.concat_map [ 0.5; 1.; 2. ] ~f:(fun tau ->
      List.map [ 1.; 2.; 4. ] ~f:(fun sigma_q -> { width; tau; sigma_q })))
;;

let kappa_grid = [ 0.25; 0.5; 1. ]

(* Highest score wins. [candidates] is listed in tie-break order (smaller
   parameters first), and the first of equal scores is kept. *)
let best scored =
  List.fold scored ~init:None ~f:(fun acc (params, s) ->
    match acc with
    | Some (_, best_s) when Float.(s <= best_s) -> acc
    | _ -> Some (params, s))
  |> Option.value_exn ~message:"Tuning.best: no candidates"
;;

let b_agent p = Agents.bayes ~width:p.width { tau = p.tau; sigma_q = p.sigma_q }

let bi_agent p kappa =
  Agents.bayes_inventory ~width:p.width ~kappa { tau = p.tau; sigma_q = p.sigma_q }
;;
