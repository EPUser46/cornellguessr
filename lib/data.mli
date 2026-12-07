type coord = {
  lat : float;
  lon : float;
}

type location = {
  coord : coord;
  photo : string;
}

type t
(* data type *)

val init : string -> t
(**[init json_path] initializes the data with a path to metadata json*)

val of_locations : ordered:bool -> location list -> t
(**[of_locations ~ordered locs] makes data from [locs]. If [ordered], [pick]
   goes through [locs] in order instead of randomly.*)

val pick : t -> Random.State.t -> location
(**[pick t rng] randomly picks a photo*)

val location_of_json : Yojson.Safe.t -> location
(**[json_to_data j] converts Yojson.Safe.t to a location object*)

val locations : t -> location array
(**[locations t] returns all the locations of data *)
