package main
Flag :: distinct bool
main :: proc() { x: Flag; y: Flag = false || x; _ = y }
