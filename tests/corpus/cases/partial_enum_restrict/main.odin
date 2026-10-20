package main
main :: proc() {
x := 1
#partial switch x {
case 1:
_ = 1
case "s":
_ = 2
}
}
