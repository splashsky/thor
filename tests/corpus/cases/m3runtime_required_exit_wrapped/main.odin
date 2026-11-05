package p
@(require_results) pair :: (proc "contextless" () -> (int, bool) {return (1), (true)})
f :: (proc "contextless" () -> bool {
	value := ((pair)()) or_return
	_ = (value)
	return (true)
})
g :: (proc "contextless" () {
	for {value := ((pair)()) or_break; _ = (value); break}
	for {value := ((pair)()) or_continue; _ = (value); break}
})
