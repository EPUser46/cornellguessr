(** The create screen, where a player makes a custom game from their own
    photos. *)

type t
(* create screen type *)

val init : unit -> t
(**[init ()] sets up the create screen. Call once when the page loads.*)

val show : t -> unit
(**[show t] makes the maps. Call right after the create screen is shown.*)
