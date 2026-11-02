package main
D :: distinct bool
C: D : true
when C { selected :: 1 } else { selected :: 2 }
main :: proc() { x: D = C; if x {}; for x { break }; _ = selected }
