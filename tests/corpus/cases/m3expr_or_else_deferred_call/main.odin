package main

finish :: proc "contextless" () {}
@(deferred_none = finish)
fallback :: proc "contextless" () -> int {return 1}
pair :: proc "contextless" () -> (int, bool) {return 0, false}
main :: proc() {a := pair() or_else (fallback()); _ = a}
