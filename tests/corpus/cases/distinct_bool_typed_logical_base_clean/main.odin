package main
Flag :: distinct bool
Other :: distinct bool
main :: proc() { x: Flag; y: bool; z: bool = y && x; _ = z }
