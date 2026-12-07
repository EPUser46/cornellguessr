open Js_of_ocaml
open Js_of_ocaml_lwt

type slot = {
  mutable photo : string option;  (* the original photo, as a data URL *)
  mutable pin : Data.coord option;  (* where the photo was taken *)
  mutable map : Map.t option;  (* made the first time the screen is shown *)
}

type t = {
  slots : slot array;
  mutable picking : int;  (* the slot the photo picker is choosing for *)
}

(* Where each slot's map starts. *)
let bakerlab : Data.coord = { lat = 42.450528; lon = -76.481892 }
let start_zoom = Some 15

let photo_types = [ "image/jpeg"; "image/png"; "image/webp" ]

let get id = Dom_html.getElementById id
let slot_id name i = Printf.sprintf "slot-%s-%d" name (i + 1)

let set_text id msg = (get id)##.textContent := Js.some (Js.string msg)
let set_msg msg = set_text "create-msg" msg

let set_hidden el b =
  if b then el##setAttribute (Js.string "hidden") (Js.string "")
  else el##removeAttribute (Js.string "hidden")

let input_value id =
  match Dom_html.getElementById_coerce id Dom_html.CoerceTo.input with
  | Some input -> Js.to_string input##.value
  | None -> ""

(* [card i] is the HTML of the card for slot [i] (counting from 0). *)
let card i =
  let n = i + 1 in
  Printf.sprintf
    {|<div class="slot" id="slot-card-%d">
  <button class="slot-photo" id="slot-photo-%d" type="button" aria-label="Choose photo %d">
    <span class="slot-num">%d</span>
    <span class="slot-add">+ Add photo</span>
    <img id="slot-img-%d" alt="" hidden>
  </button>
  <div class="slot-map" id="slot-map-%d"></div>
  <p class="slot-state" id="slot-state-%d"></p>
</div>|}
    n n n n n n n

let ready s = s.photo <> None && s.pin <> None

(* [refresh t i] updates slot [i]'s card and the download button to match the
   state. *)
let refresh t i =
  let s = t.slots.(i) in
  let state =
    match (s.photo, s.pin) with
    | None, None -> "Add a photo, then click the map where it was taken."
    | None, Some _ -> "Pin set. Now add the photo."
    | Some _, None -> "Click the map where this photo was taken."
    | Some _, Some _ -> "Ready ✓"
  in
  set_text (slot_id "state" i) state;
  let classes = (get (slot_id "card" i))##.classList in
  if ready s then classes##add (Js.string "done")
  else classes##remove (Js.string "done");
  (match
     Dom_html.getElementById_coerce (slot_id "img" i) Dom_html.CoerceTo.img
   with
  | None -> ()
  | Some img -> (
      match s.photo with
      | Some url ->
          img##.src := Js.string url;
          set_hidden img false
      | None -> set_hidden img true));
  match
    Dom_html.getElementById_coerce "download-btn" Dom_html.CoerceTo.button
  with
  | Some b -> b##.disabled := Js.bool (not (Array.for_all ready t.slots))
  | None -> ()

(* [load_image url] waits until an image has loaded [url]. Fails if the browser
   can't show the image. *)
let load_image url =
  let img = Dom_html.createImg Dom_html.document in
  let result, wake = Lwt.wait () in
  img##.onload :=
    Dom_html.handler (fun _ ->
        Lwt.wakeup_later wake (Ok img);
        Js._false);
  img##.onerror :=
    Dom_html.handler (fun _ ->
        Lwt.wakeup_later wake (Error ());
        Js._false);
  img##.src := Js.string url;
  result

(* [add_photo t i file] reads [file] and puts it in slot [i] unchanged. *)
let add_photo t i (file : File.file Js.t) =
  let open Lwt.Syntax in
  let kind = Js.to_string file##._type in
  if not (List.mem kind photo_types) then begin
    set_msg "That file type isn't supported. Use a JPEG, PNG or WebP photo.";
    Lwt.return_unit
  end
  else begin
    set_msg (Printf.sprintf "Adding photo %d…" (i + 1));
    let* url = File.readAsDataURL file in
    let url = Js.to_string url in
    (* Only keep photos the browser can show. *)
    let* loaded = load_image url in
    (match loaded with
    | Error () -> set_msg "Couldn't open that photo. Try a different one."
    | Ok _ ->
        t.slots.(i).photo <- Some url;
        set_msg "";
        refresh t i);
    Lwt.return_unit
  end

(* [download text name] makes the browser save [text] as a file called
   [name]. *)
let download text name =
  let blob = File.blob_from_string ~contentType:"application/json" text in
  let url = Dom_html.window##._URL##createObjectURL blob in
  let a = Dom_html.createA Dom_html.document in
  a##.href := url;
  a##setAttribute (Js.string "download") (Js.string name);
  Dom.appendChild Dom_html.document##.body a;
  a##click;
  Dom.removeChild Dom_html.document##.body a;
  (* Give the browser time to start the download before freeing the file. *)
  Lwt.async (fun () ->
      Lwt.map
        (fun () -> Dom_html.window##._URL##revokeObjectURL url)
        (Lwt_js.sleep 5.))

(* [save t] builds the pack from the slots and downloads it. *)
let save t =
  let locs =
    Array.to_list t.slots
    |> List.filter_map (fun s ->
        match (s.photo, s.pin) with
        | Some photo, Some coord -> Some ({ coord; photo } : Data.location)
        | _ -> None)
  in
  match
    Pack.make ~title:(input_value "pack-title")
      ~author:(input_value "pack-author") locs
  with
  | Error msg -> set_msg msg
  | Ok pack ->
      let name = Pack.file_name pack in
      download (Pack.to_string pack) name;
      set_msg
        (Printf.sprintf
           "Saved %s. Send it to a friend, who can open it with \"Play custom game\"."
           name)

let init () =
  let t =
    {
      slots = Array.init Pack.size (fun _ -> { photo = None; pin = None; map = None });
      picking = 0;
    }
  in
  (get "slots")##.innerHTML :=
    Js.string (String.concat "" (List.init Pack.size card));
  let picker =
    Dom_html.getElementById_coerce "photo-input" Dom_html.CoerceTo.input
  in
  (* Clicking a slot's photo area opens the photo picker for that slot. *)
  Array.iteri
    (fun i _ ->
      (get (slot_id "photo" i))##.onclick :=
        Dom_html.handler (fun _ ->
            t.picking <- i;
            (match picker with Some p -> p##click | None -> ());
            Js._true);
      refresh t i)
    t.slots;
  (match picker with
  | None -> ()
  | Some p ->
      p##.onchange :=
        Dom_html.handler (fun _ ->
            let i = t.picking in
            (match Js.Opt.to_option (p##.files##item 0) with
            | None -> ()
            | Some file ->
                Lwt.async (fun () ->
                    Lwt.catch
                      (fun () -> add_photo t i file)
                      (fun e ->
                        Console.console##error
                          (Js.string
                             ("Couldn't add photo: " ^ Printexc.to_string e));
                        set_msg "Couldn't read that photo.";
                        Lwt.return_unit)));
            (* Clear the picker so picking the same file again still counts. *)
            p##.value := Js.string "";
            Js._true));
  (get "download-btn")##.onclick :=
    Dom_html.handler (fun _ ->
        save t;
        Js._true);
  t

let show t =
  Array.iteri
    (fun i s ->
      match s.map with
      | Some m -> Leaflet.Map.invalidate_size m.Map.map
      | None ->
          let m = Map.create_map (slot_id "map" i) bakerlab start_zoom in
          Map.map_click_handler m (fun coord ->
              s.pin <- Some coord;
              refresh t i);
          s.map <- Some m)
    t.slots
