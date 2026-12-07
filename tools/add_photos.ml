(* Converts new HEIC photos in public/raw_photos to JPG in public/jpg_photos.
   Regenerates public/metadata.json from the GPS data of every JPG. Run with
   `make add-photos`. *)

let raw_dir = "public/raw_photos"
let jpg_dir = "public/jpg_photos"
let metadata_path = "public/metadata.json"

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

(** [regenerate_metadata ()] runs exiftool over every JPG in public/jpg_photos
    and writes the GPS metadata to public/metadata.json *)
let regenerate_metadata () =
  Printf.printf "Extracting GPS metadata\n";
  run
    (Printf.sprintf "exiftool -json -gps:all %s/*.jpg > %s" jpg_dir
       metadata_path);
  Printf.printf "Wrote %s\n" metadata_path

let () =
  convert_new_heics ();
  regenerate_metadata ()
