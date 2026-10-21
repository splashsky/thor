package main
when ODIN_VENDOR == "odin" {
A :: "v"
} else {
A :: "x"
}
when ODIN_OS_STRING == "windows" {
B :: "w"
} else {
B :: "x"
}
when ODIN_WINDOWS_SUBSYSTEM_STRING == "CONSOLE" {
C :: "c"
} else {
C :: "x"
}
when ODIN_MINIMUM_OS_VERSION == 0 {
D :: "m"
} else {
D :: "x"
}
main :: proc() {
when A + B + C + D == "vwcm" {
_ = 1
} else {
_ = nosuch_selection
}
}
