package main
main :: proc() { foreign fake { x: int }; fake :: 1; _ = x; _ = fake }
