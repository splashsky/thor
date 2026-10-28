package main
f :: proc() {}
main :: proc() {
 #unroll for i in 0..<2 do { _ = i }
}
