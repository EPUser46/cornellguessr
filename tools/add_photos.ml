(* Converts new HEIC photos in public/raw_photos to JPG in public/jpg_photos.
   Regenerates public/metadata.json from the GPS data of every JPG. Run with
   `make add-photos`. *)

(* Run from inside public/ so SourceFile paths in metadata.json come out
   relative to the web server's root (public/), not the repo root. *)
let () = Sys.chdir "public"

let raw_dir = "raw_photos"
let jpg_dir = "jpg_photos"
let metadata_path = "metadata.json"

(** [run cmd] runs the shell command [cmd], exiting with an error if it fails.
*)
let run cmd =
  if Sys.command cmd <> 0 then (
    Printf.eprintf "command failed: %s\n" cmd;
    exit 1)

(** [convert_new_heics ()] converts HEIC in public/raw_photos that doesn't
    already have a matching JPG in public/jpg_photos *)
let convert_new_heics () =
  Sys.readdir raw_dir
  |> Array.iter (fun file ->
      if Filename.check_suffix file ".HEIC" then
        let base = Filename.chop_suffix file ".HEIC" in
        let jpg_path = Filename.concat jpg_dir (base ^ ".jpg") in
        if not (Sys.file_exists jpg_path) then (
          Printf.printf "Converting %s -> %s\n" file jpg_path;
          run
            (Printf.sprintf "magick %s %s"
               (Filename.quote (Filename.concat raw_dir file))
               (Filename.quote jpg_path))))

(** [has_gps j] is true if the exiftool entry [j] has a numeric GPS latitude
    and longitude (exiftool's [-n] flag gives decimal degrees; without it
    they'd be DMS strings, which [Data.location_of_json] can't parse either). *)
let has_gps j =
  let open Yojson.Safe.Util in
  match (member "GPSLatitude" j, member "GPSLongitude" j) with
  | (`Float _ | `Int _), (`Float _ | `Int _) -> true
  | _ -> false

(** [source_file j] is the "SourceFile" field of the exiftool entry [j], or "?"
    if it's missing. *)
let source_file j =
  try Yojson.Safe.Util.(member "SourceFile" j |> to_string) with _ -> "?"

(** [regenerate_metadata ()] runs exiftool over every JPG in public/jpg_photos
    and writes the GPS metadata of the photos that have it to
    public/metadata.json. Photos without GPS data are skipped rather than
    written, since a missing lat/lon would crash [Data.location_of_json]. *)
let regenerate_metadata () =
  Printf.printf "Extracting GPS metadata...\n";
  let tmp = Filename.temp_file "add_photos" ".json" in
  (* -gps:all would match the raw EXIF GPS tags, which are unsigned
     magnitudes with a separate N/S/E/W ref; naming the tags explicitly
     resolves to the signed composite GPSLatitude/GPSLongitude instead. *)
  run
    (Printf.sprintf
       "exiftool -n -json -SourceFile -GPSLatitude -GPSLongitude %s/*.jpg > %s"
       jpg_dir tmp);
  let entries = Yojson.Safe.from_file tmp |> Yojson.Safe.Util.to_list in
  Sys.remove tmp;
  let kept, skipped = List.partition has_gps entries in
  List.iter
    (fun j -> Printf.printf "Skipping %s: no GPS data\n" (source_file j))
    skipped;
  Yojson.Safe.to_file metadata_path (`List kept);
  Printf.printf "Wrote %s (%d photos)\n" metadata_path (List.length kept)

let () =
  convert_new_heics ();
  regenerate_metadata ()
