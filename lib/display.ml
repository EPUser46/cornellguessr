open Js_of_ocaml

type game = Game.t
type leaderboard = Accounts.board
type location = Data.location

type t = {
  photo : Dom_html.imageElement Js.t;
  hud : Dom_html.element Js.t;
  result : Dom_html.element Js.t;
  status : Dom_html.element Js.t;
  leaderboard : Dom_html.tableElement Js.t;
  mutable hud_timer : Dom_html.interval_id option; (* updating hud *)
  pan_hint : Dom_html.element Js.t;
  mutable pan_x : float;
  mutable pan_y : float;
      (* Which part of the photo is showing, from 0 (left or top edge) to 100
         (right or bottom edge). 50 is the middle. *)
}

let doc = Dom_html.document
let set_text el s = el##.textContent := Js.some (Js.string s)
let set_html el s = el##.innerHTML := Js.string s

(* Settings for the ring around the timer countdown *)
let ring_radius = 29.
let ring_length = 2. *. Float.pi *. ring_radius
let round_seconds = 60.

(* Timer ring *)
let timer_html =
  Printf.sprintf
    {|<svg width="74" height="74" viewBox="0 0 74 74" aria-hidden="true">
  <defs><linearGradient id="timer-gradient" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0" stop-color="#ff9a9d"/><stop offset=".5" stop-color="#ee3a40"/><stop offset="1" stop-color="#8f1218"/>
  </linearGradient></defs>
  <circle cx="37" cy="37" r="%g" fill="none" stroke="rgba(255,255,255,.14)" stroke-width="4"/>
  <circle id="timer-ring" cx="37" cy="37" r="%g" fill="none" stroke="url(#timer-gradient)" stroke-width="4"
    stroke-linecap="round" stroke-dasharray="%g" stroke-dashoffset="0" transform="rotate(-90 37 37)"/>
</svg><b id="timer-text"></b>|}
    ring_radius ring_radius ring_length

(* ---------- Panning the photo ---------- The photo is stretched to cover the
   screen, so some of it is cut off. The player can drag it with a mouse or a
   finger to see the cut-off parts. *)

(* [number o key] is the number stored under [key] in the JavaScript object [o].
   Used to read fields of pointer events. *)
let number o key : float = Js.to_float (Js.Unsafe.get o (Js.string key))

(* [overflow d] is how many pixels of the photo are cut off left to right and
   top to bottom. Example: (0., 300.) means only the top and bottom are cut
   off. *)
let overflow d =
  let nat_w = float_of_int d.photo##.naturalWidth in
  let nat_h = float_of_int d.photo##.naturalHeight in
  let box_w = float_of_int d.photo##.clientWidth in
  let box_h = float_of_int d.photo##.clientHeight in
  if nat_w = 0. || nat_h = 0. then (0., 0.)
  else
    let scale = Float.max (box_w /. nat_w) (box_h /. nat_h) in
    ( Float.max 0. ((nat_w *. scale) -. box_w),
      Float.max 0. ((nat_h *. scale) -. box_h) )

(* [set_pan d x y] shows the part of the photo at [x], [y], each kept between 0
   and 100. *)
let set_pan d x y =
  let clamp v = Float.min 100. (Float.max 0. v) in
  d.pan_x <- clamp x;
  d.pan_y <- clamp y;
  Js.Unsafe.set d.photo##.style
    (Js.string "objectPosition")
    (Js.string (Printf.sprintf "%.1f%% %.1f%%" d.pan_x d.pan_y))

(* [show_pan_hint d] shows the "drag to look around" hint only if some of the
   photo is cut off. *)
let show_pan_hint d =
  let ox, oy = overflow d in
  if ox > 1. || oy > 1. then d.pan_hint##removeAttribute (Js.string "hidden")
  else d.pan_hint##setAttribute (Js.string "hidden") (Js.string "")

(* [enable_pan d] lets the player drag the photo. Pointer events work for both a
   mouse and a finger. *)
let enable_pan d =
  let photo = d.photo in
  (* Where the drag started and where the photo was then. *)
  let drag = ref None in
  photo##setAttribute (Js.string "draggable") (Js.string "false");
  photo##.onload :=
    Dom_html.handler (fun _ ->
        show_pan_hint d;
        Js._true);
  photo##.onpointerdown :=
    Dom_html.handler (fun ev ->
        drag := Some (number ev "clientX", number ev "clientY", d.pan_x, d.pan_y);
        (* Keep getting move events even if the pointer leaves the photo. *)
        ignore
          (Js.Unsafe.meth_call photo "setPointerCapture"
             [| Js.Unsafe.get ev (Js.string "pointerId") |]);
        photo##.classList##add (Js.string "dragging");
        d.pan_hint##setAttribute (Js.string "hidden") (Js.string "");
        Js._false);
  photo##.onpointermove :=
    Dom_html.handler (fun ev ->
        match !drag with
        | None -> Js._true
        | Some (start_x, start_y, pan_x, pan_y) ->
            let ox, oy = overflow d in
            (* Dragging right shows more of the left side, so the position goes
               down as the pointer moves right. *)
            let move start now pan over =
              if over > 0. then pan -. ((now -. start) /. over *. 100.) else pan
            in
            set_pan d
              (move start_x (number ev "clientX") pan_x ox)
              (move start_y (number ev "clientY") pan_y oy);
            Js._false);
  let stop =
    Dom_html.handler (fun _ ->
        drag := None;
        photo##.classList##remove (Js.string "dragging");
        Js._true)
  in
  photo##.onpointerup := stop;
  photo##.onpointercancel := stop

let init_round () =
  let root = Dom_html.getElementById_exn "game" in
  let photo = Dom_html.createImg doc in
  let hud = Dom_html.createDiv doc in
  let result = Dom_html.createDiv doc in
  let status = Dom_html.createP doc in
  let pan_hint = Dom_html.createDiv doc in
  hud##.className := Js.string "timer metal";
  result##.className := Js.string "stats";
  status##.className := Js.string "toast";
  pan_hint##.className := Js.string "pan-hint";
  pan_hint##setAttribute (Js.string "hidden") (Js.string "");
  set_html pan_hint
    {|<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 2v20M2 12h20M12 2l-3 3M12 2l3 3M12 22l-3-3M12 22l3-3M2 12l3-3M2 12l3 3M22 12l-3-3M22 12l-3 3"/></svg>Drag the photo to look around|};
  set_html hud timer_html;
  let leaderboard, extra =
    match
      Dom_html.getElementById_coerce "leaderboard" Dom_html.CoerceTo.table
    with
    | Some tbl -> (tbl, [])
    | None ->
        let tbl = Dom_html.createTable doc in
        (tbl, [ (tbl :> Dom.node Js.t) ])
  in
  List.iter
    (fun e -> Dom.appendChild root e)
    ([
       (photo :> Dom.node Js.t);
       (hud :> Dom.node Js.t);
       (result :> Dom.node Js.t);
       (status :> Dom.node Js.t);
       (pan_hint :> Dom.node Js.t);
     ]
    @ extra);
  let d =
    {
      photo;
      hud;
      result;
      status;
      leaderboard;
      hud_timer = None;
      pan_hint;
      pan_x = 50.;
      pan_y = 50.;
    }
  in
  enable_pan d;
  d

let reset_round d =
  set_text d.result "";
  set_text d.status "Where is this?"

let show_image d (loc : location) =
  (* Each new photo starts centered. The hint is shown again once it loads. *)
  set_pan d 50. 50.;
  d.photo##.src := Js.string loc.photo;
  d.photo##.alt := Js.string "Location photo"

(* [clock secs] is [secs] as minutes and seconds. Example: 39. is "0:39". *)
let clock secs =
  let s = int_of_float (Float.ceil (Float.max 0. secs)) in
  Printf.sprintf "%d:%02d" (s / 60) (s mod 60)

(* [stat color label value unit] is one stat card. [color] is "r" for red, "b"
   for blue or "y" for yellow. *)
let stat color label value unit =
  Printf.sprintf
    {|<div class="stat %s"><div class="k">%s</div><div class="v">%s <small>%s</small></div></div>|}
    color label value unit

let show_result d (g : game) =
  let left = Round.time_left (Game.current_round g) in
  let time = stat "y" "Time left" (clock left) "" in
  match g.Game.result with
  | Some r when Float.is_finite r.distance ->
      set_html d.result
        (stat "r" "Distance" (Printf.sprintf "%.0f" r.distance) "M AWAY"
        ^ stat "b" "Points" (Printf.sprintf "+%d" r.points) "PTS"
        ^ time)
  | _ -> set_html d.result (stat "r" "Distance" "No guess" "" ^ time)

(* get the time now *)
let now () = Js.to_float (new%js Js.date_now)##getTime /. 1000.

(* hud refresh rate *)
let hud_refresh_ms = 250.

(* stop hud *)
let stop_hud d =
  match d.hud_timer with
  | Some id ->
      Dom_html.window##clearInterval id;
      d.hud_timer <- None
  | None -> ()

(* [draw_timer left] shows [left] seconds in the timer and updates the ring. *)
let draw_timer left =
  (match Dom_html.getElementById_opt "timer-text" with
  | Some el -> set_text el (clock left)
  | None -> ());
  match Dom_html.getElementById_opt "timer-ring" with
  | Some ring ->
      let used = 1. -. Float.min 1. (left /. round_seconds) in
      ring##setAttribute
        (Js.string "stroke-dashoffset")
        (Js.string (Printf.sprintf "%.2f" (used *. ring_length)))
  | None -> ()

(* time left from stop hud *)
let show_hud d (g : game) =
  stop_hud d;
  let round = Game.current_round g in
  let draw () =
    let left = Float.max 0. (Round.time_left round) in
    draw_timer left;
    left
  in
  if draw () > 0. then
    d.hud_timer <-
      Some
        (Dom_html.window##setInterval
           (Js.wrap_callback (fun () -> if draw () <= 0. then stop_hud d))
           (Js.float hud_refresh_ms))

let show_error d msg = set_text d.status msg

(* [round_line i r] is one row of the final round list. Example: "Round 1" on
   the left and "58 m → 58" on the right. *)
let round_line i (r : Round.result) =
  let guess =
    if Float.is_finite r.distance then Printf.sprintf "%.0f m" r.distance
    else "No guess"
  in
  Printf.sprintf "<div><span>Round %d</span><span>%s → <b>%d</b></span></div>"
    (i + 1) guess r.points

let show_final (_ : t) (g : game) =
  let results =
    List.map snd (Game.finished_rounds g)
    @
    match Game.result g with
    | Some r -> [ r ]
    | None -> []
  in
  (match Dom_html.getElementById_opt "final-text" with
  | Some el ->
      set_html el
        (Printf.sprintf "Your total is <b>%d points</b>. The higher the better."
           (Game.total_points g))
  | None -> ());
  match Dom_html.getElementById_opt "final-rounds" with
  | Some el -> set_html el (String.concat "" (List.mapi round_line results))
  | None -> ()

(* Number of leaderboard rows to display *)
let leaderboard_size = 10

let show_leaderboard d (l : leaderboard) =
  let table = d.leaderboard in
  table##.innerHTML := Js.string "";
  let add_row cells =
    let tr = Dom_html.createTr doc in
    List.iter
      (fun s ->
        let cell = Dom_html.createTd doc in
        set_text cell s;
        Dom.appendChild tr cell)
      cells;
    Dom.appendChild table tr
  in
  match Accounts.top leaderboard_size l with
  | [] -> add_row [ ""; "No scores yet"; "" ]
  | entries ->
      List.iteri
        (fun i (e : Accounts.entry) ->
          add_row [ string_of_int (i + 1); e.name; string_of_int e.score ])
        entries
