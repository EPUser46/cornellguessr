open OUnit2
open Cornellguessr

(**[approx] checks if two floats are within tolerance *)
let approx a b tolerance = abs_float (a -. b) < tolerance

let test_data_init _ =
let json = "../public/metadata_test.json" in
let jpg_photo = "jpg_photos/IMG_6138.jpg" in
let data = Data.init json in
let loc = (Data.locations data).(0) in
assert (approx loc.coord.lat 42.4464 1e-4);
assert (approx loc.coord.lon (-76.4859) 1e-4);
assert (loc.photo = jpg_photo)

let test_data_pick _ =
let json = "../public/metadata_test.json" in
  let jpg_photo = "jpg_photos/IMG_6138.jpg" in
  let data = Data.init json in
  let rng = Random.State.make_self_init () in
  let loc = Data.pick data rng in
  assert (approx loc.coord.lat 42.4464 1e-4);
  assert (approx loc.coord.lon (-76.4859) 1e-4);
  assert (loc.photo = jpg_photo)

let test_data_skips_missing_gps _ =
  let json = "../public/metadata_test_bad_gps.json" in
  let data = Data.init json in
  assert_equal 1 (Array.length (Data.locations data)) ~printer:string_of_int

(* [loc i] is a made-up location whose photo is named after [i]. *)
let loc i : Data.location =
  {
    coord = { lat = float_of_int i; lon = float_of_int (-i) };
    photo = "photo" ^ string_of_int i;
  }

let five = List.init 5 loc
let photo_of (l : Data.location) = l.photo

let test_ordered_pick _ =
  let data = Data.of_locations ~ordered:true five in
  let rng = Random.State.make [| 1 |] in
  let picked = List.init 5 (fun _ -> photo_of (Data.pick data rng)) in
  assert_equal (List.map photo_of five) picked
    ~printer:(String.concat ", ")

let test_ordered_pick_wraps _ =
  let data = Data.of_locations ~ordered:true five in
  let rng = Random.State.make [| 1 |] in
  for _ = 1 to 5 do
    ignore (Data.pick data rng)
  done;
  assert_equal "photo0" (photo_of (Data.pick data rng)) ~printer:Fun.id

let test_ordered_are_separate _ =
  (* Each ordered data remembers its own place. *)
  let rng = Random.State.make [| 1 |] in
  let a = Data.of_locations ~ordered:true five in
  ignore (Data.pick a rng);
  let b = Data.of_locations ~ordered:true five in
  assert_equal "photo0" (photo_of (Data.pick b rng)) ~printer:Fun.id;
  assert_equal "photo1" (photo_of (Data.pick a rng)) ~printer:Fun.id

let test_random_pick_from_list _ =
  let data = Data.of_locations ~ordered:false five in
  let rng = Random.State.make [| 7 |] in
  for _ = 1 to 50 do
    assert_bool "picked a photo from the list"
      (List.mem (Data.pick data rng) five)
  done

let test_of_locations_locations _ =
  let data = Data.of_locations ~ordered:true five in
  assert_equal (Array.of_list five) (Data.locations data)

let test_game_plays_pack_in_order _ =
  (* A whole game picks every location once, in order. *)
  let data = Data.of_locations ~ordered:true five in
  let rec play g acc =
    let acc = photo_of (Round.location (Game.current_round g)) :: acc in
    let g = Game.submit (Game.place_pin g { lat = 0.; lon = 0. }) in
    if Game.round_number g = Game.total_rounds then List.rev acc
    else play (Game.next_round g) acc
  in
  let played = play (Game.init (Random.State.make [| 3 |]) data) [] in
  assert_equal (List.map photo_of five) played ~printer:(String.concat ", ")

let tests =
  "test suite"
  >::: [
         ("a trivial test" >:: fun _ -> assert_equal 0 0);
         "test initializing data.t" >:: test_data_init;
         "test picking a photo from data.t" >:: test_data_pick;
         "test that entries missing GPS data are skipped"
         >:: test_data_skips_missing_gps;
         "ordered data picks in order" >:: test_ordered_pick;
         "ordered data wraps after the last photo" >:: test_ordered_pick_wraps;
         "ordered data each keep their own place" >:: test_ordered_are_separate;
         "random data picks from its list" >:: test_random_pick_from_list;
         "of_locations keeps the locations" >:: test_of_locations_locations;
         "a game plays ordered data in order" >:: test_game_plays_pack_in_order;
       ]

let _ = run_test_tt_main tests
