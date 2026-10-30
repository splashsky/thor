package main
Flag :: distinct bool
Other :: distinct bool
main :: proc() { x: Flag; y: Other; z: Flag = x && y; _ = z }
