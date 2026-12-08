.PHONY: build run clean test test-browser coverage add-photos

PORT = 8000

build:
	dune build public/index.html

run: build
	cd _build/default/public && python3 -m http.server $(PORT)

# run Ocaml tests
test:
	dune runtest

# run OCaml tests with bisect and make a coverage report in _coverage/
coverage:
	rm -rf _coverage
	mkdir -p _coverage/data
	BISECT_FILE=$(CURDIR)/_coverage/data/bisect dune test --instrument-with bisect_ppx --force
	bisect-ppx-report html --coverage-path _coverage/data -o _coverage
	bisect-ppx-report summary --coverage-path _coverage/data --per-file

# run browser tests
test-browser:
	dune exec --profile browser ./test/test_browser_map.exe

clean:
	dune clean

# converts new HEIC photos to JPG and regenerates public/metadata.json
add-photos:
	dune exec tools/add_photos.exe