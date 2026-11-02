package main
main :: proc() { foreign { x: Missing; y: Other }; _ = x; _ = y }
