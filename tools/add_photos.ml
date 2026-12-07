(* Converts new HEIC photos in public/raw_photos to JPG in public/jpg_photos.
   Generates public/metadata.json from the GPS data of JPGs. Run with `make
   add-photos`. *)

(* Webserver's root *)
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

(** [has_gps j] is true if the exiftool entry [j] has a valid GPS latitude and
    longitude. *)
let has_gps j =
  let open Yojson.Safe.Util in
  match (member "GPSLatitude" j, member "GPSLongitude" j) with
  | (`Float _ | `Int _), (`Float _ | `Int _) -> true
  | _ -> false

(** [source_file j] is the "SourceFile" field of the exiftool entry *)
let source_file j =
  try Yojson.Safe.Util.(member "SourceFile" j |> to_string) with _ -> "?"

(** [regenerate_metadata ()] runs exiftool over JPGs in public/jpg_photos and
    writes the GPS metadata of the photos to public/metadata.json*)
let generate_metadata () =
  Printf.printf "Extracting GPS metadata...\n";
  let tmp = Filename.temp_file "add_photos" ".json" in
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
  generate_metadata ()
