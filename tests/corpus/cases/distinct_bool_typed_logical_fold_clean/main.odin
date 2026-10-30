package main
Flag :: distinct bool
Other :: distinct bool
main :: proc() { x: Flag : true; y: Other : false; z :: x || y; _ = z }
