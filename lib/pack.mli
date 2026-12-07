(** A custom game ("pack") that a player makes from their own photos and saves
    to a file to send to other players. The photos are stored inside the file
    as data URLs, so the file is all another player needs to play it.

    File format (JSON):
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
  start : Data.coord;  (** Where the map starts each round. *)
  zoom : int;  (** The map's zoom at the start of each round. *)
  locations : Data.location list;  (** The rounds, in the order they're played. *)
}

val size : int
(** [size] is the number of photos in a pack, one per round (5). *)

val max_file_bytes : int
(** [max_file_bytes] is the largest pack file the game will open. *)

val make : title:string -> author:string -> Data.location list -> (t, string) result
(** [make ~title ~author locs] is a pack with the photos and answers [locs], in
    that order. The map start is chosen with [start_view]. [title] and [author]
    are trimmed and shortened if too long, and an empty title becomes
    ["Custom game"]. [Error msg] explains the problem if [locs] doesn't hold
    exactly [size] locations, a location is impossible, or a photo isn't a
    JPEG, PNG or WebP data URL. *)

val of_string : string -> (t, string) result
(** [of_string s] reads a pack from the text of a pack file. [Error msg] gives a
    message to show the player if [s] isn't a valid pack: not JSON, the wrong
    version, missing fields, or anything [make] rejects. A missing or invalid
    ["start"] is replaced by [start_view] of the locations. *)

val to_string : t -> string
(** [to_string p] is the text of the pack file for [p], in the format above.
    [of_string (to_string p)] is [Ok p] for any [p] made by [make]. *)

val start_view : Data.location list -> Data.coord * int
(** [start_view locs] is a map center and zoom that shows the whole area around
    [locs]: the center is their average position and the zoom is close enough
    to see the area without showing any one answer. It is Baker Lab at zoom 16
    if [locs] is empty. *)

val data : t -> Data.t
(** [data p] is fresh game data that plays the photos of [p] in order. *)

val id : t -> string
(** [id p] is a short id for [p] that is the same every time the same pack is
    loaded. Used to keep a separate leaderboard for each pack. *)

val file_name : t -> string
(** [file_name p] is the name to save [p] under, made from its title. Example:
    title ["Ithaca Waterfalls!"] gives ["ithaca-waterfalls.cornellguessr.json"]. *)
