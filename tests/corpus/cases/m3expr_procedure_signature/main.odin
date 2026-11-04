package main
identity :: proc(value: int) -> int { return value }
main :: proc() { _ = identity(7) }
