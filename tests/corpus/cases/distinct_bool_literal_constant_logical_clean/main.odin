package main
Flag :: distinct bool
main :: proc() { x: Flag : true; y: Flag = x && false; _ = y }
