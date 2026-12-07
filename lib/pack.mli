(** A custom game made from a player's own photos, saved as a JSON file.

    Example file:
    {v
    {
      "version": 1,
      "title": "Ithaca Waterfalls",
      "author": "Angie",
      "start": { "lat": 42.45, "lon": -76.48, "zoom": 15 },
      "locations": [
        { "SourceFile": "data:image/jpeg;base64,...",
          "GPSLatitude": 42.45, "GPSLongitude": -76.47 },
        ...
      ]
    }
    v} *)

type t = {
  title : string;
  author : string;
  start : Data.coord;  (** where the map starts *)
  zoom : int;  (** the map's starting zoom *)
  locations : Data.location list;  (** the rounds, in order *)
}

val size : int
(**[size] is the number of photos in a pack (5)*)

val max_file_bytes : int
(**[max_file_bytes] is the largest pack file the game will open*)

val make : title:string -> author:string -> Data.location list -> (t, string) result
(**[make ~title ~author locs] makes a pack, or returns an error message if
   [locs] isn't valid*)

val of_string : string -> (t, string) result
(**[of_string s] reads a pack from a file's text, or returns an error message*)

val to_string : t -> string
(**[to_string p] is the file text for pack [p]*)

val start_view : Data.location list -> Data.coord * int
(**[start_view locs] is a map center and zoom that shows the area around
   [locs]*)

val data : t -> Data.t
(**[data p] is new game data that plays [p]'s photos in order*)

val id : t -> string
(**[id p] is a short id for [p], used for its leaderboard*)

val file_name : t -> string
(**[file_name p] is the file name to save [p] under, made from its title*)
