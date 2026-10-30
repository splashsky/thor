package main
Flag :: distinct bool
main :: proc() { x: Flag : true; y: Flag : false; z :: x == y; _ = z }
