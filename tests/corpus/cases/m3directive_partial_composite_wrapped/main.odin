package p

f :: proc(x: int) {
    _ = #partial ([2]int{(x), (2)})
    _ = #partial ([]int{(x), (2)})
    _ = #partial (struct {a, b: int}{a = (x)})
}
