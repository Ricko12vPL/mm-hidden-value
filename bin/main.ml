open! Core
open Mm_hidden_value

(* Alphas whose break-even spreads PROTOCOL.md pre-registers. *)
let alphas = [ 0.1; 0.2; 0.3; 0.5 ]

let predict () =
  let d = Gm.deal_distribution () in
  printf "mean V %.4f\n" (Gm.mean d);
  printf "alpha,ask,bid,spread\n";
  List.iter alphas ~f:(fun alpha ->
    let ask = Gm.break_even_ask d ~alpha in
    let bid = Gm.break_even_bid d ~alpha in
    printf "%.2f,%.4f,%.4f,%.4f\n" alpha ask bid (ask -. bid))
;;

let () =
  match Sys.get_argv () with
  | [| _; "predict" |] -> predict ()
  | _ -> prerr_endline "usage: main predict"; exit 2
;;
