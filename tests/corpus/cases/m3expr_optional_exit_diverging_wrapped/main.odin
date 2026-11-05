package main
stop :: proc "contextless" () -> ! { for {} }
f :: proc() -> bool { ((stop()) or_return); return true }
g :: proc() { ((stop()) or_break) }
main :: proc() {}
