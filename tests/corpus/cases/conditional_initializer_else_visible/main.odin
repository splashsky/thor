package main
f :: proc() -> (int, bool) {
return 1, true
}
main :: proc() {
if x, ok := f(); ok {
_, _ = x, ok
} else {
_, _ = x, ok
}
}
