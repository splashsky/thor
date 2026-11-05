package p
Mode :: "favor_size"
@(optimization_mode=(Mode)) f :: (#force_no_inline proc() {})
@(optimization_mode=(Mode)) g :: (#force_inline proc() {})
