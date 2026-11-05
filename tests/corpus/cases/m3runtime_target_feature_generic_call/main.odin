package p
@(enable_target_feature="avx2")
f :: proc "contextless" (a: int, $Offset: int) -> int {return a + Offset}
g :: proc "contextless" () { _ = f(1, 2) }
