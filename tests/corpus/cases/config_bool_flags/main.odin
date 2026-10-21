package main
when !ODIN_DISABLE_ASSERT {
A :: 1
} else {
A :: 2
}
when !ODIN_NO_CRT {
B :: 10
} else {
B :: 20
}
when ODIN_USE_SEPARATE_MODULES {
C :: 100
} else {
C :: 200
}
when !ODIN_TEST {
D :: 1000
} else {
D :: 2000
}
main :: proc() {
when A + B + C + D == 1111 {
_ = 1
} else {
_ = nosuch_selection
}
}
