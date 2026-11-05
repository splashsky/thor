package p
@(private="file", require_results, enable_target_feature="avx2")
f :: #force_inline proc "c" (a: int, $Offset: int) -> int {return a + Offset}
