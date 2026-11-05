package p
@(enable_target_feature="neon") f :: proc "contextless" () {}
g :: proc "contextless" () {f()}
