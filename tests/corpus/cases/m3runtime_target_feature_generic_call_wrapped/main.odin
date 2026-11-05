package p
Feature :: "avx2"
@(enable_target_feature=(Feature))
f :: (proc "contextless" (a: (int), $Offset: (int)) -> (int) {return (a + Offset)})
g :: proc "contextless" () { _ = (f)((1), (2)) }
