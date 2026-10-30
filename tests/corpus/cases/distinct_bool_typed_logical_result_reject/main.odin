package main
Flag :: distinct bool
Other :: distinct bool
main :: proc() { x: Flag; y: Other; z: Other = x && y; _ = z }
