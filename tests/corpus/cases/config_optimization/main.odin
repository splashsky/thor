package main
when ODIN_OPTIMIZATION_MODE == .Minimal {
V :: 1
} else {
V :: 2
}
main :: proc() {
when V == 1 {
_ = 1
} else {
_ = nosuch_selection
}
}
