package main
main :: proc() { foreign { @(thread_local) x: int } }
