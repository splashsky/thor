package main
foreign libc { x: int }
foreign { libc: int }
foreign import libc "system:c"
main :: proc() { _ = x; _ = libc }
