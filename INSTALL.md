# Installing CornellGuessr

We tested these instructions on macOS 27 (Apple Silicon) with OCaml 5.3.0 and opam 2.6.
They should also work on Windows through WSL (Ubuntu). Native Windows isn't supported.

Run every command from the project folder (the one with `dune-project` in it).

## 1. Get the code

Unzip `source.zip`, or clone the repo:

`git clone https://github.com/EPUser46/cornellguessr.git`

`cd cornellguessr`

## 2. Make a fresh opam switch

You need opam installed first ([opam.ocaml.org/doc/Install.html](https://opam.ocaml.org/doc/Install.html)).

`opam switch create cornellguessr 5.3.0`

`eval $(opam env)`

## 3. Install dependencies

`opam install . --deps-only --with-test`

This installs everything in `cornellguessr.opam`, including Leaflet, js_of_ocaml, Lwt, Yojson, OUnit, and bisect_ppx.

You also need Python 3 to serve the page (`python3 --version` to check). It comes with macOS and Ubuntu.

The photos and `public/metadata.json` are already in the project, so there's nothing else to download.

## 4. Build and run the tests

`dune build`

`dune test`

Every test suite should print `OK`.

To see test coverage:

`make coverage`

`open _coverage/index.html` (on WSL, open the file in your browser instead)

## 5. Play

`make run`

Then open http://localhost:8000 in Chrome, Firefox, or Safari. Stop the server with Ctrl-C.

Try a game:
1. Click **Play**.
2. Look at the photo. You can drag it to see more of it.
3. Click the map where you think the photo was taken. You can click again to move your pin.
4. Click **Guess**. A red line goes from your pin to the real spot, and you see how far off you were, your points (5000 max), and the time you had left.
5. Click **Next round**. If you let the timer run out, the round ends by itself (0 points if you didn't place a pin).
6. After round 5, click **See results**. Type your name and click **Save score**. Your score shows up on the leaderboard with your place.
7. Click **Main menu** to play again.

Try a custom game:
1. On the start screen, click **Create a game**.
2. Give it a title, add 5 photos (JPEG, PNG, or WebP, like ones from `public/jpg_photos`), and click the map to set where each one was taken.
3. Click **Download game**. This saves a `.json` file.
4. Back on the start screen, click **Play custom game** and pick that file. You play your 5 photos in order.

## Optional: browser tests (Playwright)

`opam pin add playwright https://github.com/dmytro-melno/ocaml-playwright.git`

`opam install eio_main`

`ocaml-playwright install chromium`

`make test-browser`

## Optional: adding photos

You don't need this to play. It's for adding new photos to the game.

1. `brew install exiftool imagemagick` on macOS, or `sudo apt install libimage-exiftool-perl imagemagick` on WSL/Ubuntu
2. If the image is a .HEIC file, put it in `public/raw_photos`
3. If the image is a .jpg file, put it in `public/jpg_photos`
4. `make add-photos`

Photos without GPS data are skipped.

## Installation check
Someone do this, then write your info below in the placeholders please - Clarice
Followed on a fresh clone and a fresh opam switch by: **NAME**, **OS**, OCaml **VERSION**, on Dec 7, 2026.
