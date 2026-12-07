Install dependencies (leaflet in dune-project):
`opam install . --deps-only --with-test`

Install Ocaml-Playwright to test browser:
`opam pin add playwright https://github.com/dmytro-melno/ocaml-playwright.git`
`opam install eio_main`
`ocaml-playwright install chromium`

To add new photos/locations:
1. `brew install exiftool imagemagick` for macos or `sudo apt install libimage-exiftool-perl imagemagick` for windows
2. If image is a .HEIC file, add to to public/raw_photos
3. If image is a .jpg file, add to public/jpg_photos
4. run `make add-photos` in the terminal
