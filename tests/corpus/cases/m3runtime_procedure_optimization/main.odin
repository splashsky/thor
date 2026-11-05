package p
@(optimization_mode="favor_size") f :: #force_no_inline proc() {}
@(optimization_mode="favor_size") g :: #force_inline proc() {}
