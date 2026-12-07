type coord = {
  lat : float;
  lon : float;
}

type location = {
  coord : coord;
  photo : string;
}

type t
(** The photos a game picks from. Campus play picks a random photo each round;
    custom (pack) play goes through its photos in order. *)

val init : string -> t
(**[init json_path] initializes the data with a path to metadata json. [pick]
   on the result picks randomly.*)

val of_locations : ordered:bool -> location list -> t
(**[of_locations ~ordered locs] is data holding [locs]. If [ordered] is true,
   [pick] returns [locs] in order (ignoring the rng) and wraps back to the first
   one after the last; otherwise [pick] picks randomly. An ordered [t] remembers
   how far it has got, so make a new one for every game. Requires: [locs] is
   not empty.*)

val pick : t -> Random.State.t -> location
(**[pick t rng] picks a photo: randomly using [rng], or the next one in order if
   [t] was made with [of_locations ~ordered:true].*)

val location_of_json : Yojson.Safe.t -> location
(**[location_of_json j] converts Yojson.Safe.t to a location object. Raises
   [Yojson.Safe.Util.Type_error] if a field is missing or has the wrong type.*)

val locations : t -> location array
(**[locations t] returns all the locations of data *)
