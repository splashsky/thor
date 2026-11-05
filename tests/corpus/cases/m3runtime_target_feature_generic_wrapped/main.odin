package p
Features :: "avx2"
@(private="file", require_results, enable_target_feature=(Features))
f :: (#force_inline proc "c" (a: (int), $Offset: (int)) -> (int) {return (a + Offset)})
