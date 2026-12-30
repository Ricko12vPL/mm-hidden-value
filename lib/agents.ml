open! Core

(* Agents of PROTOCOL.md section 4. Every agent is a pure function of the
   view it is given, so a game is determined by the deal alone. *)

let own_sum (v : Game.view) = Array.sum (module Int) v.cards ~f:Fn.id
let own_position (v : Game.view) = v.positions.(v.seat)

(* m0: E[V] from own cards only. *)
let m0 (v : Game.view) = Deck.mean_given_seen v.cards

(* Quote [width] around [center]: bid = floor(center - width/2 + 0.5),
   halves round up (PROTOCOL.md section 9, item 3). *)
let quote_around ~center ~width : Game.quote =
  let bid = Float.iround_down_exn (center -. (Float.of_int width /. 2.) +. 0.5) in
  { bid; ask = bid + width }
;;

(* Buy if the estimate exceeds the ask by more than [edge], sell if the bid
   exceeds the estimate by more than [edge], otherwise pass. *)
let respond_with ~estimate ~edge (q : Game.quote) =
  if Float.(estimate -. of_int q.ask > edge)
  then Game.Buy
  else if Float.(of_int q.bid -. estimate > edge)
  then Game.Sell
  else Game.Pass
;;

(* --- Posterior over the opponent's hand sum S --------------------------- *)

type model =
  { tau : float (* response noise *)
  ; sigma_q : float (* standard deviation of the opponent's quote midpoint *)
  }

(* The opponent's own estimate of V if its hand sums to [s]. *)
let opponent_estimate s = Deck.mean_given ~count:Deck.hand_size ~sum:s
let logistic x = 1. /. (1. +. Float.exp (-.x))

(* Log-likelihood of one public event given S. Quotes by the opponent are
   evidence about its estimate; so are its responses to our quotes. Our own
   quotes and responses carry no information about S. *)
let log_likelihood model ~me (t : Game.trade) s =
  let m = opponent_estimate s in
  if t.maker <> me
  then (
    let mid = Float.of_int (t.quote.bid + t.quote.ask) /. 2. in
    let z = (mid -. m) /. model.sigma_q in
    -0.5 *. z *. z)
  else (
    let p_buy = logistic ((m -. Float.of_int t.quote.ask) /. model.tau) in
    let p_sell = logistic ((Float.of_int t.quote.bid -. m) /. model.tau) in
    let p =
      match t.action with
      | Buy -> p_buy
      | Sell -> p_sell
      | Pass -> 1. -. p_buy -. p_sell
    in
    Float.log (Float.max p 1e-300))
;;

(* Posterior over S: (S, probability). The prior counts the 3-card hands of
   each sum among the 37 cards we cannot see. *)
let posterior model (v : Game.view) =
  let prior =
    Deck.subset_sums ~counts:(Deck.counts_without v.cards) ~draw:Deck.hand_size
  in
  let log_post =
    List.map prior ~f:(fun (s, ways) ->
      let ll =
        List.sum (module Float) v.history ~f:(fun t -> log_likelihood model ~me:v.seat t s)
      in
      s, Float.log (Float.of_int ways) +. ll)
  in
  let top =
    List.fold log_post ~init:Float.neg_infinity ~f:(fun acc (_, l) -> Float.max acc l)
  in
  let weights = List.map log_post ~f:(fun (s, l) -> s, Float.exp (l -. top)) in
  let z = List.sum (module Float) weights ~f:snd in
  List.map weights ~f:(fun (s, w) -> s, w /. z)
;;

(* Posterior mean of V: E[V | own cards, S] averaged over the posterior. *)
let posterior_mean model (v : Game.view) =
  let c = own_sum v in
  List.sum (module Float) (posterior model v) ~f:(fun (s, p) ->
    p *. Deck.mean_given ~count:(2 * Deck.hand_size) ~sum:(c + s))
;;

(* --- Development agents -------------------------------------------------- *)

let fixed ?(name = "F") ?(width = 4) ?(shift = 0.) () : Game.agent =
  let estimate v = m0 v +. shift in
  { name
  ; quote = (fun v -> quote_around ~center:(estimate v) ~width)
  ; respond = (fun v q -> respond_with ~estimate:(estimate v) ~edge:0. q)
  }
;;

let bayes ?(name = "B") ~width model : Game.agent =
  { name
  ; quote = (fun v -> quote_around ~center:(posterior_mean model v) ~width)
  ; respond = (fun v q -> respond_with ~estimate:(posterior_mean model v) ~edge:0. q)
  }
;;

(* Shifts its quotes against its position: long, it quotes lower to sell. *)
let bayes_inventory ?(name = "BI") ~width ~kappa model : Game.agent =
  { name
  ; quote =
      (fun v ->
        let center = posterior_mean model v -. (kappa *. Float.of_int (own_position v)) in
        quote_around ~center ~width)
  ; respond = (fun v q -> respond_with ~estimate:(posterior_mean model v) ~edge:0. q)
  }
;;

let sniper_model = { tau = 1.; sigma_q = 2. }

let sniper ?(name = "S") ?(theta = 2.) () : Game.agent =
  { name
  ; quote =
      (fun v -> quote_around ~center:(posterior_mean sniper_model v) ~width:Game.max_width)
  ; respond =
      (fun v q -> respond_with ~estimate:(posterior_mean sniper_model v) ~edge:theta q)
  }
;;

(* --- Sealed agents (PROTOCOL.md section 4) ------------------------------- *)

(* Mirrors its information in rounds 0-3 and passes as taker; plays F from
   round 4 on. *)
let bluffer () : Game.agent =
  let f = fixed ~name:"T7" () in
  let bluffing (v : Game.view) = v.round < 4 in
  { name = "T7"
  ; quote =
      (fun v ->
        if bluffing v
        then quote_around ~center:((2. *. Deck.mean_given_seen [||]) -. m0 v) ~width:4
        else f.quote v)
  ; respond = (fun v q -> if bluffing v then Game.Pass else f.respond v q)
  }
;;

(* Not guarded: section 9, item 2 allows tests on hand-made views. Playing
   them on deals goes through [Tournament], which checks UNSEAL. *)
let sealed_definitions () =
  [ fixed ~name:"T1" ~width:2 ()
  ; fixed ~name:"T2" ~width:7 ()
  ; sniper ~name:"T3" ~theta:1. ()
  ; sniper ~name:"T4" ~theta:4. ()
  ; bayes ~name:"T5" ~width:3 { tau = 4.; sigma_q = 8. }
  ; fixed ~name:"T6" ~shift:2. ()
  ; bluffer ()
  ]
;;
