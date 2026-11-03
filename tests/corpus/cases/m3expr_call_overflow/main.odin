package p

f :: proc "contextless" (x: i8) {}
g :: proc() { f(256) }
