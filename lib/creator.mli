(** The create screen, where a player makes a custom game from their own photos
    and downloads it as a pack file (see {!Pack}).

    It needs these elements in the page: [#create-screen], [#slots],
    [#photo-input], [#pack-title], [#pack-author], [#create-msg] and
    [#download-btn]. Nothing is uploaded anywhere: the photos are read in
    the browser and only end up, unchanged, in the downloaded file. *)

type t
(** The create screen's state: the photo and answer pin of each slot. *)

val init : unit -> t
(** [init ()] fills [#slots] with one card per round and sets up the photo
    picker and the download button. Call it once when the page loads. *)

val show : t -> unit
(** [show t] gets the screen ready to use. Call it right after
    [#create-screen] is shown: the maps are made (or resized) here because
    Leaflet can't size a map inside a hidden element. *)
