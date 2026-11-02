package main
foreign import libc "system:c"
main :: proc() { libc := 1; foreign libc { x: int }; _ = libc; _ = x }
