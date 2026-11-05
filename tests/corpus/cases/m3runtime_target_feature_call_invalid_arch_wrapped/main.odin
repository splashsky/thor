package p
Feature :: "neon"
@(enable_target_feature=(Feature)) f :: (proc "contextless" () {})
g :: proc "contextless" () {(f)()}
