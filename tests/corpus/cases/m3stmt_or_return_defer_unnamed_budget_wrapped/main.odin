package main
f :: proc(b: bool) -> (int, bool) { defer (b) or_return; missing(); return 0, true }
main :: proc() {}
