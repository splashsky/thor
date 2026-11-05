package main

@(require_results)
ready :: (proc "contextless" () -> (bool) {return (true)})
check_conditions :: (proc "contextless" () {
	if ((ready)()) {}
	for ((ready)()) {break}
})
main :: proc() {(check_conditions)()}
