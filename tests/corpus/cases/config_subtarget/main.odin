package main
when ODIN_PLATFORM_SUBTARGET == .Default {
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
