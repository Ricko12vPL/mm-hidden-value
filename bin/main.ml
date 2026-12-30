open! Core
open Mm_hidden_value

(* Alphas whose break-even spreads PROTOCOL.md pre-registers. *)
let alphas = [ 0.1; 0.2; 0.3; 0.5 ]

let rec mkdir_p dir =
  if not (Stdlib.Sys.file_exists dir)
  then (
    mkdir_p (Filename.dirname dir);
    Stdlib.Sys.mkdir dir 0o755)
;;

let write_csv path ~header rows =
  mkdir_p (Filename.dirname path);
  Out_channel.write_lines path (header :: rows);
  printf "wrote %s (%d rows)\n" path (List.length rows)
;;

let predict () =
  let d = Gm.deal_distribution () in
  printf "mean V %.4f\n" (Gm.mean d);
  printf "alpha,ask,bid,spread\n";
  List.iter alphas ~f:(fun alpha ->
    let ask = Gm.break_even_ask d ~alpha in
    let bid = Gm.break_even_bid d ~alpha in
    printf "%.2f,%.4f,%.4f,%.4f\n" alpha ask bid (ask -. bid))
;;

(* --- Tuning (tuning seeds only) ------------------------------------------ *)

let selected_path = "results/dev/selected.txt"

let tune () =
  let seeds = Tournament.tuning_seeds in
  let b_scored =
    List.map Tuning.b_grid ~f:(fun p ->
      let s = Tuning.score (Tuning.b_agent p) seeds in
      printf "B width %d tau %g sigma_q %g: %.4f\n%!" p.width p.tau p.sigma_q s;
      p, s)
  in
  write_csv
    "results/dev/tuning_b.csv"
    ~header:"width,tau,sigma_q,score"
    (List.map b_scored ~f:(fun ((p : Tuning.b_params), s) ->
       sprintf "%d,%g,%g,%.6f" p.width p.tau p.sigma_q s));
  let b, _ = Tuning.best b_scored in
  let k_scored =
    List.map Tuning.kappa_grid ~f:(fun kappa ->
      let s = Tuning.score (Tuning.bi_agent b kappa) seeds in
      printf "BI kappa %g: %.4f\n%!" kappa s;
      kappa, s)
  in
  write_csv
    "results/dev/tuning_bi.csv"
    ~header:"kappa,score"
    (List.map k_scored ~f:(fun (k, s) -> sprintf "%g,%.6f" k s));
  let kappa, _ = Tuning.best k_scored in
  mkdir_p (Filename.dirname selected_path);
  Out_channel.write_lines
    selected_path
    [ sprintf "width %d" b.width
    ; sprintf "tau %g" b.tau
    ; sprintf "sigma_q %g" b.sigma_q
    ; sprintf "kappa %g" kappa
    ];
  printf "selected: width %d tau %g sigma_q %g kappa %g\n" b.width b.tau b.sigma_q kappa
;;

let selected () =
  let fields =
    In_channel.read_lines selected_path
    |> List.map ~f:(fun line ->
      match String.split line ~on:' ' with
      | [ k; v ] -> k, v
      | _ -> failwithf "bad line in %s: %s" selected_path line ())
  in
  let get k = List.Assoc.find_exn fields ~equal:String.equal k in
  ( { Tuning.width = Int.of_string (get "width")
    ; tau = Float.of_string (get "tau")
    ; sigma_q = Float.of_string (get "sigma_q")
    }
  , Float.of_string (get "kappa") )
;;

let development_agents () =
  let b, kappa = selected () in
  [ Agents.fixed (); Tuning.b_agent b; Tuning.bi_agent b kappa; Agents.sniper () ]
;;

let outcome_rows (a : Game.agent) (b : Game.agent) outcomes =
  List.map outcomes ~f:(fun (o : Tournament.outcome) ->
    sprintf "%s,%s,%d,%d,%d" a.name b.name o.seed o.pnl o.trades)
;;

let outcome_header = "agent,opponent,seed,pnl,trades"

(* Every unordered pair once; the analysis negates for the other side. *)
let round_robin agents seeds =
  List.concat_mapi agents ~f:(fun i a ->
    List.concat_map (List.drop agents (i + 1)) ~f:(fun b ->
      printf "%s vs %s\n%!" a.Game.name b.Game.name;
      outcome_rows a b (Tournament.play_pair a b seeds)))
;;

(* Pilot: the development agents on the 2,000 pilot deals, for N. *)
let pilot () =
  write_csv
    "results/dev/pilot.csv"
    ~header:outcome_header
    (round_robin (development_agents ()) Tournament.pilot_seeds)
;;

(* Final tournament: needs UNSEAL=1, runs once. The per-deal file (about
   70 MB) goes to runs/ and is not committed; its SHA-256 goes into the
   report (PROTOCOL.md section 9, item 15). *)
let final_path = "runs/tournament.csv"

let final () =
  if Stdlib.Sys.file_exists final_path
  then failwithf "%s exists: the final tournament runs once" final_path ();
  let seeds = Tournament.final_seeds () in
  let agents = development_agents () @ Tournament.sealed_agents () in
  write_csv final_path ~header:outcome_header (round_robin agents seeds)
;;

(* --- Glosten-Milgrom simulations ----------------------------------------- *)

let gm_first () =
  let n = 1_000_000 in
  let rows =
    List.concat_map alphas ~f:(fun alpha ->
      Gm_sim.first_trade_counts ~alpha ~n
      |> List.map ~f:(fun ((batch, kind, value), count) ->
        sprintf "%.2f,%d,%s,%d,%d" alpha batch kind value count))
  in
  write_csv "runs/gm_first_trade_counts.csv" ~header:"alpha,batch,kind,value,count" rows
;;

let gm_sequential () =
  let alpha = 0.3 in
  let rounds = Game.rounds in
  let n = 200_000 in
  let tree = Gm_sim.quote_tree ~alpha ~rounds in
  let games = List.init n ~f:(Gm_sim.sequential_game tree ~alpha ~rounds) in
  let rows maker pick =
    List.concat_mapi (List.chunks_of games ~length:Gm_sim.batch_size) ~f:(fun batch chunk ->
      List.init rounds ~f:(fun round ->
        let outcomes = List.map chunk ~f:(fun g -> List.nth_exn (pick g) round) in
        sprintf
          "%s,%d,%d,%.6f,%.6f,%d"
          maker
          batch
          round
          (List.sum (module Float) outcomes ~f:(fun o -> o.Gm_sim.pnl))
          (List.sum (module Float) outcomes ~f:(fun o -> o.spread))
          (List.length outcomes)))
  in
  write_csv
    "runs/gm_sequential_batches.csv"
    ~header:"maker,batch,round,pnl_sum,spread_sum,n"
    (rows "updating" fst @ rows "static" snd)
;;

let () =
  match Sys.get_argv () with
  | [| _; "predict" |] -> predict ()
  | [| _; "tune" |] -> tune ()
  | [| _; "pilot" |] -> pilot ()
  | [| _; "gm-first" |] -> gm_first ()
  | [| _; "gm-sequential" |] -> gm_sequential ()
  | [| _; "final" |] -> final ()
  | _ ->
    prerr_endline "usage: main (predict | tune | pilot | gm-first | gm-sequential | final)";
    exit 2
;;
