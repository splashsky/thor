package main
foreign import libc "system:c"
main :: proc() { a :: libc; when false { a :: 1 }; _ = a }
