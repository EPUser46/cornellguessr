open OUnit2
open Cornellguessr

let jpeg = "data:image/jpeg;base64,/9j/AAAA"

(* [loc i] is a valid location near campus with a small fake JPEG. *)
let loc i : Data.location =
  {
    coord = { lat = 42.45 +. (0.001 *. float_of_int i); lon = -76.48 };
    photo = jpeg ^ string_of_int i;
  }

let five = List.init 5 loc

let make_ok ?(title = "Test game") ?(author = "Tester") locs =
  match Pack.make ~title ~author locs with
  | Ok p -> p
  | Error msg -> assert_failure ("expected Ok, got Error: " ^ msg)

let assert_error = function
  | Ok _ -> assert_failure "expected Error, got Ok"
  | Error _ -> ()

(* [json_with_locations items] is a pack file holding [items] as its locations
   (each one already JSON text). *)
let json_with_locations items =
  Printf.sprintf {|{"version": 1, "title": "T", "author": "", "locations": [%s]}|}
    (String.concat "," items)

let item ?(photo = jpeg) ?(lat = "42.45") ?(lon = "-76.48") () =
  Printf.sprintf {|{"SourceFile": "%s", "GPSLatitude": %s, "GPSLongitude": %s}|}
    photo lat lon

let five_items () = List.init 5 (fun _ -> item ())

let make_tests =
  [
    ( "make keeps the locations in order" >:: fun _ ->
      assert_equal five (make_ok five).locations );
    ( "make cleans the title and author" >:: fun _ ->
      let p = make_ok ~title:"  Hi  " ~author:" Me " five in
      assert_equal "Hi" p.title ~printer:Fun.id;
      assert_equal "Me" p.author ~printer:Fun.id );
    ( "make uses a default title" >:: fun _ ->
      assert_equal "Custom game" (make_ok ~title:"   " five).title
        ~printer:Fun.id );
    ( "make shortens a long title" >:: fun _ ->
      let p = make_ok ~title:(String.make 500 'a') five in
      assert_bool "title is short" (String.length p.title <= 60) );
    ( "make rejects 4 photos" >:: fun _ ->
      assert_error (Pack.make ~title:"" ~author:"" (List.init 4 loc)) );
    ( "make rejects 6 photos" >:: fun _ ->
      assert_error (Pack.make ~title:"" ~author:"" (List.init 6 loc)) );
    ( "make rejects an impossible latitude" >:: fun _ ->
      let bad = { (loc 0) with coord = { lat = 91.; lon = 0. } } in
      assert_error (Pack.make ~title:"" ~author:"" (bad :: List.tl five)) );
    ( "make rejects nan" >:: fun _ ->
      let bad = { (loc 0) with coord = { lat = nan; lon = 0. } } in
      assert_error (Pack.make ~title:"" ~author:"" (bad :: List.tl five)) );
    ( "make rejects a photo from a website" >:: fun _ ->
      let bad = { (loc 0) with photo = "http://example.com/a.jpg" } in
      assert_error (Pack.make ~title:"" ~author:"" (bad :: List.tl five)) );
    ( "make rejects an SVG photo" >:: fun _ ->
      let bad = { (loc 0) with photo = "data:image/svg+xml;base64,AAAA" } in
      assert_error (Pack.make ~title:"" ~author:"" (bad :: List.tl five)) );
    ( "make accepts PNG and WebP photos" >:: fun _ ->
      let png = { (loc 0) with photo = "data:image/png;base64,AAAA" } in
      let webp = { (loc 1) with photo = "data:image/webp;base64,AAAA" } in
      ignore (make_ok (png :: webp :: List.tl (List.tl five))) );
  ]

let file_tests =
  [
    ( "to_string then of_string gives the same pack" >:: fun _ ->
      let p = make_ok ~title:"Ithaca Waterfalls" ~author:"Angie" five in
      assert_equal (Ok p) (Pack.of_string (Pack.to_string p)) );
    ( "of_string keeps non-English titles" >:: fun _ ->
      let p = make_ok ~title:"Café ☕ tour" five in
      match Pack.of_string (Pack.to_string p) with
      | Ok p' -> assert_equal "Café ☕ tour" p'.title ~printer:Fun.id
      | Error msg -> assert_failure msg );
    ( "of_string reads a hand-written file" >:: fun _ ->
      match Pack.of_string (json_with_locations (five_items ())) with
      | Ok p -> assert_equal 5 (List.length p.locations) ~printer:string_of_int
      | Error msg -> assert_failure msg );
    ( "of_string picks a start view if there isn't one" >:: fun _ ->
      match Pack.of_string (json_with_locations (five_items ())) with
      | Ok p ->
          let start, zoom = Pack.start_view p.locations in
          assert_equal start p.start;
          assert_equal zoom p.zoom ~printer:string_of_int
      | Error msg -> assert_failure msg );
    ( "of_string rejects text that isn't JSON" >:: fun _ ->
      assert_error (Pack.of_string "hello") );
    ( "of_string rejects a campus metadata file" >:: fun _ ->
      assert_error (Pack.of_string ("[" ^ item () ^ "]")) );
    ( "of_string rejects a file with no version" >:: fun _ ->
      assert_error
        (Pack.of_string
           (Printf.sprintf {|{"locations": [%s]}|}
              (String.concat "," (five_items ())))) );
    ( "of_string rejects a newer version" >:: fun _ ->
      assert_error
        (Pack.of_string
           (Printf.sprintf {|{"version": 2, "locations": [%s]}|}
              (String.concat "," (five_items ())))) );
    ( "of_string rejects 4 photos" >:: fun _ ->
      assert_error
        (Pack.of_string (json_with_locations (List.init 4 (fun _ -> item ())))) );
    ( "of_string rejects a missing location" >:: fun _ ->
      let missing = {|{"SourceFile": "data:image/jpeg;base64,AAAA"}|} in
      assert_error
        (Pack.of_string (json_with_locations (missing :: List.tl (five_items ())))) );
    ( "of_string rejects an impossible longitude" >:: fun _ ->
      assert_error
        (Pack.of_string
           (json_with_locations (item ~lon:"200" () :: List.tl (five_items ())))) );
    ( "of_string rejects a photo from a website" >:: fun _ ->
      assert_error
        (Pack.of_string
           (json_with_locations
              (item ~photo:"https://example.com/a.jpg" () :: List.tl (five_items ())))) );
  ]

let other_tests =
  [
    ( "start_view of nothing is Baker Lab" >:: fun _ ->
      let start, zoom = Pack.start_view [] in
      assert_bool "near Baker Lab"
        (Round.haversine_m start { lat = 42.450528; lon = -76.481892 } < 1.);
      assert_equal 16 zoom ~printer:string_of_int );
    ( "start_view is the middle of the locations" >:: fun _ ->
      let start, _ = Pack.start_view [ loc 0; loc 2 ] in
      assert_bool "in the middle"
        (Round.haversine_m start (loc 1).coord < 1.) );
    ( "start_view zooms out for far apart locations" >:: fun _ ->
      let near = Pack.start_view five |> snd in
      let far =
        Pack.start_view
          [ loc 0; { (loc 1) with coord = { lat = 40.71; lon = -74.0 } } ]
        |> snd
      in
      assert_bool "zoomed out more" (far < near) );
    ( "id is the same for the same pack" >:: fun _ ->
      let p = make_ok five in
      match Pack.of_string (Pack.to_string p) with
      | Ok p' -> assert_equal (Pack.id p) (Pack.id p') ~printer:Fun.id
      | Error msg -> assert_failure msg );
    ( "id differs for different packs" >:: fun _ ->
      assert_bool "different ids"
        (Pack.id (make_ok ~title:"A" five) <> Pack.id (make_ok ~title:"B" five)) );
    ( "data plays the pack in order" >:: fun _ ->
      let d = Pack.data (make_ok five) in
      let rng = Random.State.make [| 1 |] in
      assert_equal five (List.init 5 (fun _ -> Data.pick d rng)) );
    ( "file_name is made from the title" >:: fun _ ->
      assert_equal "ithaca-waterfalls.cornellguessr.json"
        (Pack.file_name (make_ok ~title:"Ithaca Waterfalls!" five))
        ~printer:Fun.id );
    ( "file_name with no letters" >:: fun _ ->
      assert_equal "custom-game.cornellguessr.json"
        (Pack.file_name (make_ok ~title:"☕☕" five))
        ~printer:Fun.id );
  ]

let tests = "pack tests" >::: make_tests @ file_tests @ other_tests
let _ = run_test_tt_main tests
