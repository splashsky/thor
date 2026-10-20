package main
f :: proc($T: typeid = int, v: T) -> T {
return v
}
main :: proc() {
x := f(3)
_ = x
}
