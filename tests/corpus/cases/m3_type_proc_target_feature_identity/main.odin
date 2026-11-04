package main
@(require_target_feature="sse2") required :: proc() {}
@(enable_target_feature="avx") enabled :: proc() {}
plain :: proc() {}
#assert(type_of(required) == type_of(enabled))
#assert(type_of(required) == type_of(plain))
main :: proc() {}
