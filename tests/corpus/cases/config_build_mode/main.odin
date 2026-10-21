package main
when ODIN_BUILD_MODE == .Executable {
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
