open Js_of_ocaml
open Cornellguessr
open Js_of_ocaml_lwt

let metadata_path = "/static/metadata.json"

(* Starting coordinates for the map. *)
let bakerlab_coord : Data.coord = { lat = 42.450528; lon = -76.481892 }
let default_zoom = Some 16

(* [on_click id f] runs [f ()] whenever the button with id [id] is clicked. *)
let on_click id f =
  let button = Dom_html.getElementById id in
  button##.onclick :=
    Dom_html.handler (fun _ ->
        f ();
        Js._true)

(* [set_disabled id b] disables the button with id [id] if [b] is true. *)
let set_disabled id b =
  match Dom_html.getElementById_coerce id Dom_html.CoerceTo.button with
  | Some button -> button##.disabled := Js.bool b
  | None -> ()

(* [set_text id msg] shows [msg] as the text of the element with id [id]. *)
let set_text id msg =
  (Dom_html.getElementById id)##.textContent := Js.some (Js.string msg)

(* [set_html id s] sets the HTML inside the element with id [id] to [s]. *)
let set_html id s = (Dom_html.getElementById id)##.innerHTML := Js.string s

(* [set_status msg] shows [msg] under the Play button on the start screen. *)
let set_status msg = set_text "status" msg

(* [set_hidden id b] hides the element with id [id] if [b] is true, and shows it
   if [b] is false. *)
let set_hidden id b =
  let el = Dom_html.getElementById id in
  if b then el##setAttribute (Js.string "hidden") (Js.string "")
  else el##removeAttribute (Js.string "hidden")

(* [set_round_over b] switches the game screen to the end-of-round layout if [b]
   is true, and back to the playing layout if [b] is false. *)
let set_round_over b =
  let classes = (Dom_html.getElementById "game-screen")##.classList in
  if b then classes##add (Js.string "round-over")
  else classes##remove (Js.string "round-over")

(* [resize_map map_record] tells Leaflet the map's box changed size. *)
let resize_map (map_record : Map.t) = Leaflet.Map.invalidate_size map_record.map

(* [show_round_bar ~over g] shows the round bar and the total points. Example:
   "1 ✓ | Round 2 | 3 | 4 | 5 | 58 pts". *)
let show_round_bar ~over g =
  let current = Game.round_number g in
  let part i =
    let n = i + 1 in
    if n < current || (n = current && over) then
      Printf.sprintf {|<span class="done">%d ✓</span>|} n
    else if n = current then
      Printf.sprintf {|<span class="on">Round %d</span>|} n
    else Printf.sprintf "<span>%d</span>" n
  in
  let points =
    if over then ""
    else
      Printf.sprintf {|<span class="pts">%d pts</span>|} (Game.total_points g)
  in
  set_html "round-bar"
    (String.concat "" (List.init Game.total_rounds part) ^ points)

(* Size of the photo collage on the start screen. *)
let collage_columns = 6
let collage_rows = 4

(* [fill_collage rng locs] fills the start screen collage with the photos in
   [locs] in a random order. *)
let fill_collage rng (locs : Data.location array) =
  let n = Array.length locs in
  if n > 0 then begin
    let photos = Array.map (fun (l : Data.location) -> l.photo) locs in
    (* Shuffle *)
    for i = n - 1 downto 1 do
      let j = Random.State.int rng (i + 1) in
      let tmp = photos.(i) in
      photos.(i) <- photos.(j);
      photos.(j) <- tmp
    done;
    let img k = Printf.sprintf {|<img src="%s" alt="">|} photos.(k mod n) in
    let column c =
      {|<div class="col">|}
      ^ String.concat ""
          (List.init collage_rows (fun r -> img ((c * collage_rows) + r)))
      ^ "</div>"
    in
    set_html "collage" (String.concat "" (List.init collage_columns column))
  end

(* The key the leaderboard is saved under in localStorage. *)
let leaderboard_key = "cornellguessr-leaderboard"

(* [load_leaderboard ()] is the saved leaderboard, or an empty one if nothing is
   saved yet or the saved text can't be read. *)
let load_leaderboard () =
  match Js.Optdef.to_option Dom_html.window##.localStorage with
  | None -> Accounts.empty
  | Some storage -> (
      match Js.Opt.to_option (storage##getItem (Js.string leaderboard_key)) with
      | None -> Accounts.empty
      | Some saved -> (
          match Accounts.of_json (Js.to_string saved) with
          | Ok board -> board
          | Error _ -> Accounts.empty))

(* [save_leaderboard board] saves [board] to localStorage so it's saved when the
   page is reloaded. *)
let save_leaderboard board =
  match Js.Optdef.to_option Dom_html.window##.localStorage with
  | None -> ()
  | Some storage ->
      storage##setItem
        (Js.string leaderboard_key)
        (Js.string (Accounts.to_json board))

(* [highlight_row n] marks row [n] of the leaderboard table (counting from 1) as
   the player's own row. *)
let highlight_row n =
  match
    Dom_html.getElementById_coerce "leaderboard" Dom_html.CoerceTo.table
  with
  | None -> ()
  | Some table -> (
      match Js.Opt.to_option (table##.rows##item (n - 1)) with
      | Some row -> row##.classList##add (Js.string "you")
      | None -> ())

(* [game_loop game display round_over] ticks the timer of [!game] once every
   second and updates the countdown until the round has a result or
   [!round_over] is true. *)
let rec game_loop game display round_over =
  if !round_over then Lwt.return_unit
  else
    match Game.result !game with
    | Some _ -> Lwt.return_unit
    | None ->
        let%lwt () = Lwt_js.sleep 1.0 in
        if !round_over then Lwt.return_unit
        else begin
          game := Game.game_tick !game 1.0;
          Display.show_hud display !game;
          game_loop game display round_over
        end

(* [submit_guess game display map_record round_over] ends the current round
   once, and does nothing if [!round_over] is already true. It draws a line from
   the pin to the real location if a pin was placed and shows the round's
   stats. *)
let submit_guess (game : Game.t ref) display map_record round_over =
  if not !round_over then begin
    round_over := true;
    (match !game.pin with
    | None -> ()
    | Some pin ->
        let answer = (Round.location (Game.current_round !game)).coord in
        Map.create_line pin answer map_record);
    Display.show_result display !game;
    show_round_bar ~over:true !game;
    set_text "round-title"
      (Printf.sprintf "END OF ROUND %d" (Game.round_number !game));
    set_html "round-total"
      (Printf.sprintf "Total <b>%d</b>" (Game.total_points !game));
    if Game.round_number !game = Game.total_rounds then
      set_html "next-btn" "<span>SEE RESULTS</span>";
    set_round_over true;
    resize_map map_record
  end

(* [start_round_timer game display map_record round_over] starts the timer for
   the current round. [round_over] flags when the round is over. When the loop
   stops, the round is only submitted if time ran out. If Guess or Next round
   already ended it the timer does nothing. *)
let start_round_timer game display map_record round_over =
  Display.show_hud display !game;
  Lwt.async (fun () ->
      let%lwt () = game_loop game display round_over in
      if not !round_over then begin
        game := Game.submit !game;
        submit_guess game display map_record round_over
      end;
      Lwt.return_unit)

(* [player_name ()] is the text in the name box. *)
let player_name () =
  match
    Dom_html.getElementById_coerce "player-name" Dom_html.CoerceTo.input
  with
  | Some input -> String.trim (Js.to_string input##.value)
  | None -> ""

let () =
  let display = Display.init_round () in

  (* Load leaderboard. *)
  let board = ref (load_leaderboard ()) in
  Display.show_leaderboard display !board;

  (* Load the photo data and start game. *)
  match Data.init metadata_path with
  | exception e ->
      set_status ("Couldn't start the game: " ^ Printexc.to_string e);
      set_disabled "start-btn" true
  | data ->
      fill_collage (Random.State.make_self_init ()) (Data.locations data);
      let game = ref (Game.init (Random.State.make_self_init ()) data) in

      (* Flags whether the current round is over. *)
      let round_over = ref (ref true) in

      (* The map is made the first time it is needed, after the game screen is
         shown, because Leaflet can't size a map inside a hidden element. *)
      let map =
        lazy
          (let map_record = Map.create_map "map" bakerlab_coord default_zoom in
           (* Event handler for map pin place. *)
           (* Pins can only be placed while the round is still going. *)
           Map.map_click_handler
             ~enabled:(fun () -> not !(!round_over))
             map_record
             (fun coords ->
               game := Game.place_pin !game coords);
           map_record)
      in
      set_status "";

      (* [start_round ()] sets up the screen for the current round of [!game]
         and starts its timer. *)
      let start_round () =
        !round_over := true;
        round_over := ref false;
        let map_record = Lazy.force map in
        set_round_over false;
        resize_map map_record;
        Display.reset_round display;
        Map.reset_map map_record bakerlab_coord default_zoom;
        Display.show_image display (Round.location (Game.current_round !game));
        show_round_bar ~over:false !game;
        start_round_timer game display map_record !round_over
      in

      (* [start_game ()] clears the last game and starts a new game. *)
      let start_game () =
        game := Game.init (Random.State.make_self_init ()) data;
        set_hidden "finish" true;
        set_html "next-btn" "<span>NEXT ROUND</span>";
        start_round ()
      in

      (* Event handler for starting the game. *)
      on_click "start-btn" (fun () ->
          set_hidden "start-screen" true;
          set_hidden "game-screen" false;
          start_game ());

      (* Event handler for guess submit. *)
      on_click "guess-btn" (fun () ->
          match !game.pin with
          | None ->
              Display.show_error display "Click the map to place a pin first."
          | Some _ ->
              game := Game.submit !game;
              submit_guess game display (Lazy.force map) !round_over);

      (* Event handler for next round; for the last round it shows the game over
         screen. *)
      on_click "next-btn" (fun () ->
          if Game.round_number !game < Game.total_rounds then begin
            game := Game.next_round !game;
            start_round ()
          end
          else begin
            Display.show_final display !game;
            set_text "save-msg" "";
            set_disabled "save-btn" false;
            set_hidden "finish" false
          end);

      (* Event handler for saving the score at the end of the game. *)
      on_click "save-btn" (fun () ->
          match player_name () with
          | "" -> set_text "save-msg" "Enter your name first."
          | name -> (
              let entry : Accounts.entry =
                { name; score = Game.total_points !game }
              in
              board := Accounts.add !board entry;
              save_leaderboard !board;
              Display.show_leaderboard display !board;
              set_disabled "save-btn" true;
              match Accounts.rank !board entry with
              | Some n ->
                  highlight_row n;
                  set_text "save-msg"
                    (Printf.sprintf "Saved! You placed #%d." n)
              | None -> set_text "save-msg" "Saved!"));

      (* Event handler for going back to the start screen. *)
      on_click "menu-btn" (fun () ->
          set_hidden "finish" true;
          set_hidden "game-screen" true;
          set_hidden "start-screen" false)
