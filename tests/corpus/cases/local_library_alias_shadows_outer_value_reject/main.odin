package main
foreign import libc "system:c"
main :: proc() { a := 1; { a :: libc; _ = a }; _ = a }
