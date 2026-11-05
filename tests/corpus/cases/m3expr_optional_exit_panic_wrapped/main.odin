package main
f :: proc() -> int { ((#panic("x")) or_return); return 0 }
g :: proc() { ((#panic("x")) or_break); ((#panic("x")) or_continue) }
main :: proc() {}
