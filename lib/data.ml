type coord = {
  lat : float;
  lon : float;
}

type location = {
  coord : coord;
  photo : string;
}

(* [Random locs] is campus play: every pick is a random photo from [locs].
   [Ordered (locs, next)] is pack play: picks go through [locs] in order, and
   [!next] is the index of the next photo to pick. *)
type t =
  | Random of location array
  | Ordered of location array * int ref

let locations (data : t) : location array =
  match data with
  | Random locs | Ordered (locs, _) -> locs

let pick (data : t) (rng : Random.State.t) : location =
  match data with
  | Random locs -> locs.(Random.State.int rng (Array.length locs))
  | Ordered (locs, next) ->
      (* Wraps back to the start if picked more times than there are photos. *)
      let loc = locs.(!next mod Array.length locs) in
      incr next;
      loc

let of_locations ~(ordered : bool) (locs : location list) : t =
  let locs = Array.of_list locs in
  if ordered then Ordered (locs, ref 0) else Random locs

let location_of_json (j : Yojson.Safe.t) : location =
  let open Yojson.Safe.Util in
  {
    coord =
      {
        lat = j |> member "GPSLatitude" |> to_float;
        lon = j |> member "GPSLongitude" |> to_float;
      };
    photo = j |> member "SourceFile" |> to_string;
  }

(* Entries with missing or malformed GPS data fail to parse are skipped *)
let init (json_path : string) : t =
  let open Yojson.Safe.Util in
  Random
    (Yojson.Safe.from_file json_path
    |> to_list
    |> List.filter_map (fun j ->
        try Some (location_of_json j) with Type_error _ -> None)
    |> Array.of_list)
