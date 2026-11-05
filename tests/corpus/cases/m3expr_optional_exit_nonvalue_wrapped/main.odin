package main
nop :: proc() {}
f :: proc() -> bool { ((nop()) or_return); ((int) or_return); return true }
g :: proc() { ((nop()) or_break); ((int) or_continue) }
main :: proc() {}
