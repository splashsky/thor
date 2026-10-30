package main
Flag :: distinct bool
main :: proc() { x: Flag; y: Flag = x && true; _ = y }
