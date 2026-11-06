package main

@(enable_target_feature = ("neon"))
work :: (proc "contextless" () {})

main :: proc() {
	(work)()
}
