package main
main :: proc() {
when ODIN_OS == .Linux {
_ = 1
} else when ODIN_OS == .Windows {
_ = 2
} else {
_ = 3
}
}
