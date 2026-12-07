type t = {
  title : string;
  author : string;
  start : Data.coord;
  zoom : int;
  locations : Data.location list;
}

let size = Game.total_rounds
let max_file_bytes = 100_000_000
let version = 1
let max_title_length = 60
let max_author_length = 40
let default_title = "Custom game"

(* Where the campus game starts, used when there's nothing better. *)
let bakerlab : Data.coord = { lat = 42.450528; lon = -76.481892 }
let default_zoom = 16

let ( let* ) = Result.bind

(* Only images stored inside the file are allowed, so a pack can't load
   anything from another website. *)
let photo_prefixes =
  [
    "data:image/jpeg;base64,"; "data:image/png;base64,"; "data:image/webp;base64,";
  ]

let valid_photo s =
  List.exists (fun prefix -> String.starts_with ~prefix s) photo_prefixes

(* Comparisons with nan are false, so nan is rejected too. *)
let valid_coord ({ lat; lon } : Data.coord) =
  lat >= -90. && lat <= 90. && lon >= -180. && lon <= 180.

(* [clean max s] is [s] trimmed and cut to at most [max] bytes. *)
let clean max s =
  let s = String.trim s in
  if String.length s > max then String.trim (String.sub s 0 max) else s

let start_view (locs : Data.location list) =
  match locs with
  | [] -> (bakerlab, default_zoom)
  | _ ->
      let n = float_of_int (List.length locs) in
      let sum f = List.fold_left (fun acc (l : Data.location) -> acc +. f l) 0. locs in
      let center : Data.coord =
        { lat = sum (fun l -> l.coord.lat) /. n; lon = sum (fun l -> l.coord.lon) /. n }
      in
      (* How far the farthest photo is from the center, at least 150 m. *)
      let spread =
        List.fold_left
          (fun acc (l : Data.location) ->
            Float.max acc (Round.haversine_m center l.coord))
          150. locs
      in
      (* A 600 px wide map at zoom z is about [width0 /. 2^z] meters across.
         Pick the closest zoom that still fits 3 times the spread. *)
      let width0 =
        40_075_016. *. cos (center.lat *. Float.pi /. 180.) *. 600. /. 256.
      in
      let z = Float.to_int (Float.log2 (width0 /. (3. *. spread))) in
      (center, max 1 (min default_zoom z))

(* [check_location i loc] is [Ok loc] if photo number [i] is allowed in a pack. *)
let check_location i (loc : Data.location) =
  if not (valid_coord loc.coord) then
    Error (Printf.sprintf "Photo %d has an impossible location." i)
  else if not (valid_photo loc.photo) then
    Error (Printf.sprintf "Photo %d isn't a JPEG, PNG or WebP image." i)
  else Ok loc

(* [all rs] is [Ok] of every value in [rs], or the first [Error]. *)
let rec all = function
  | [] -> Ok []
  | r :: rs ->
      let* x = r in
      let* xs = all rs in
      Ok (x :: xs)

let check_count n =
  if n = size then Ok ()
  else
    Error
      (Printf.sprintf "A game needs exactly %d photos, but this one has %d." size n)

let build ~title ~author ~view locs =
  let* () = check_count (List.length locs) in
  let* locations = all (List.mapi (fun i l -> check_location (i + 1) l) locs) in
  let start, zoom = match view with Some v -> v | None -> start_view locations in
  let title = clean max_title_length title in
  Ok
    {
      title = (if title = "" then default_title else title);
      author = clean max_author_length author;
      start;
      zoom;
      locations;
    }

let make ~title ~author locs = build ~title ~author ~view:None locs

let not_a_game = "This file isn't a CornellGuessr game."

(* [read_start j] is the "start" view saved in a pack, if there is a valid one. *)
let read_start j =
  let open Yojson.Safe.Util in
  try
    let s = member "start" j in
    let c : Data.coord =
      { lat = member "lat" s |> to_number; lon = member "lon" s |> to_number }
    in
    let z = member "zoom" s |> to_int in
    if valid_coord c && z >= 1 && z <= 18 then Some (c, z) else None
  with Type_error _ -> None

(* [read_location i j] is photo number [i] of a pack file. *)
let read_location i j =
  match Data.location_of_json j with
  | loc -> Ok loc
  | exception Yojson.Safe.Util.Type_error _ ->
      Error (Printf.sprintf "Photo %d is missing its image or location." i)

let of_string s =
  let open Yojson.Safe.Util in
  match Yojson.Safe.from_string s with
  | exception Yojson.Json_error _ -> Error not_a_game
  | j -> (
      try
        let* () =
          match member "version" j with
          | `Int v when v = version -> Ok ()
          | `Int v when v > version ->
              Error "This game was made with a newer version of CornellGuessr."
          | _ -> Error not_a_game
        in
        let* items =
          match member "locations" j with
          | `List items -> Ok items
          | _ -> Error not_a_game
        in
        let* () = check_count (List.length items) in
        let* locs = all (List.mapi (fun i item -> read_location (i + 1) item) items) in
        let text key = Option.value ~default:"" (member key j |> to_string_option) in
        build ~title:(text "title") ~author:(text "author") ~view:(read_start j) locs
      with Type_error _ -> Error not_a_game)

let to_json p : Yojson.Safe.t =
  `Assoc
    [
      ("version", `Int version);
      ("title", `String p.title);
      ("author", `String p.author);
      ( "start",
        `Assoc
          [ ("lat", `Float p.start.lat); ("lon", `Float p.start.lon); ("zoom", `Int p.zoom) ]
      );
      ( "locations",
        `List
          (List.map
             (fun (l : Data.location) ->
               `Assoc
                 [
                   ("SourceFile", `String l.photo);
                   ("GPSLatitude", `Float l.coord.lat);
                   ("GPSLongitude", `Float l.coord.lon);
                 ])
             p.locations) );
    ]

let to_string p = Yojson.Safe.to_string (to_json p)
let data p = Data.of_locations ~ordered:true p.locations
let id p = String.sub (Digest.to_hex (Digest.string (to_string p))) 0 12

let file_name p =
  (* Letters and digits are kept; every other run of characters becomes one
     dash. *)
  let b = Buffer.create (String.length p.title) in
  String.iter
    (fun c ->
      match Char.lowercase_ascii c with
      | ('a' .. 'z' | '0' .. '9') as c -> Buffer.add_char b c
      | _ ->
          let n = Buffer.length b in
          if n > 0 && Buffer.nth b (n - 1) <> '-' then Buffer.add_char b '-')
    p.title;
  let slug = Buffer.contents b in
  let slug =
    if String.ends_with ~suffix:"-" slug then String.sub slug 0 (String.length slug - 1)
    else slug
  in
  (if slug = "" then "custom-game" else slug) ^ ".cornellguessr.json"
