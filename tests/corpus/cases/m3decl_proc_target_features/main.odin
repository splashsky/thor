package features

@(require_target_feature="sse2") basic :: proc() {}
@(require_target_feature="avx2") gated :: proc() {}
@(enable_target_feature="avx2") boosted :: proc() {}
