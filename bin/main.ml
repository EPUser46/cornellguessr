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

(* [set_status msg] shows [msg] in the status line at the top of the page. *)
let set_status msg =
  let status = Dom_html.getElementById "status" in
  status##.textContent := Js.some (Js.string msg)

(* [show_round_number g] shows which round [g] is on. Example: "Round 2 of
   5". *)
let show_round_number g =
  set_status
    (Printf.sprintf "Round %d of %d" (Game.round_number g) Game.total_rounds)

(* [set_hidden id b] hides the element with id [id] if [b] is true, and shows it
   if [b] is false. *)
let set_hidden id b =
  let el = Dom_html.getElementById id in
  if b then el##setAttribute (Js.string "hidden") (Js.string "")
  else el##removeAttribute (Js.string "hidden")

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

(* [check_end game] turns on Next round if there are rounds left, otherwise it
   shows the total score, the name box, and Play again. *)
let check_end game =
  if Game.round_number !game < Game.total_rounds then
    set_disabled "next-btn" false
  else begin
    set_status
      (Printf.sprintf "Game over! Total: %d points" (Game.total_points !game));
    set_hidden "finish" false;
    set_hidden "play-again-btn" false
  end

(* [submit_guess game display map_record round_over] ends the current round
   once, and does nothing if [!round_over] is already true. If a pin was placed,
   it shows the result and draws a line from the pin to the real location. *)
let submit_guess (game : Game.t ref) display map_record round_over =
  if not !round_over then begin
    round_over := true;
    (match !game.pin with
    | None -> Display.show_error display "No Guess."
    | Some pin ->
        Display.show_result display !game;
        let answer = (Round.location (Game.current_round !game)).coord in
        Map.create_line pin answer map_record);
    Display.show_hud display !game;
    set_disabled "guess-btn" true;
    check_end game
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
  | Some input -> Js.to_string input##.value
  | None -> ""

let () =
  let display = Display.init_round () in

  (* Load leaderboard. *)
  let board = ref (load_leaderboard ()) in
  Display.show_leaderboard display !board;

  (* Load the photo data. If it fails, the game can't start. *)
  match Data.init metadata_path with
  | exception e ->
      set_status "Couldn't start the game.";
      set_disabled "start-btn" true;
      Display.show_error display ("Couldn't load data: " ^ Printexc.to_string e)
  | data ->
      let game = ref (Game.init (Random.State.make_self_init ()) data) in

      (* Flags whether the current round is over. *)
      let round_over = ref (ref true) in

      let map =
        lazy
          (let map_record = Map.create_map "map" bakerlab_coord default_zoom in
           (* Event handler for map pin place. *)
           Map.map_click_handler map_record (fun coords ->
               game := Game.place_pin !game coords);
           map_record)
      in
      set_status "Click Start to play.";

      (* [start_game ()] clears the last game and starts a new game. *)
      let start_game () =
        !round_over := true;
        round_over := ref false;
        game := Game.init (Random.State.make_self_init ()) data;
        let map_record = Lazy.force map in
        Display.reset_round display;
        Map.reset_map map_record bakerlab_coord default_zoom;
        Display.show_image display (Round.location (Game.current_round !game));
        show_round_number !game;
        set_disabled "guess-btn" false;
        set_disabled "next-btn" true;
        set_hidden "finish" true;
        set_hidden "play-again-btn" true;
        start_round_timer game display map_record !round_over
      in

      (* Event handler for starting the game. *)
      on_click "start-btn" (fun () ->
          set_hidden "start-screen" true;
          set_hidden "game-screen" false;
          start_game ());

      (* Event handler for playing again. *)
      on_click "play-again-btn" start_game;

      (* Event handler for guess submit. *)
      on_click "guess-btn" (fun () ->
          match !game.pin with
          | None ->
              Display.show_error display "Click the map to place a pin first."
          | Some _ ->
              game := Game.submit !game;
              submit_guess game display (Lazy.force map) !round_over);

      (* Event handler for saving the score at the end of the game. *)
      on_click "save-btn" (fun () ->
          match player_name () with
          | "" -> Display.show_error display "Enter your name first."
          | name -> (
              let entry : Accounts.entry =
                { name; score = Game.total_points !game }
              in
              board := Accounts.add !board entry;
              save_leaderboard !board;
              Display.show_leaderboard display !board;
              set_hidden "finish" true;
              match Accounts.rank !board entry with
              | Some n ->
                  set_status (Printf.sprintf "Score saved! You placed #%d." n)
              | None -> set_status "Score saved!"));

      (* Event handler for next round. *)
      on_click "next-btn" (fun () ->
          !round_over := true;
          round_over := ref false;
          game := Game.next_round !game;
          start_round_timer game display (Lazy.force map) !round_over;
          Display.reset_round display;
          Display.show_image display (Round.location (Game.current_round !game));
          Map.reset_map (Lazy.force map) bakerlab_coord default_zoom;
          show_round_number !game;
          set_disabled "guess-btn" false;
          set_disabled "next-btn" true)
