package main

@(require_results)
value :: (#force_inline proc "contextless" () -> (int) {return (7)})
choose :: (proc "contextless" (flag: (bool)) -> (int) {
	return ((0) if (flag) else ((value)()))
})
main :: proc() {assert(((choose)((false))) == (7))}
