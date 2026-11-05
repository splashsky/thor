package main

@require_results
value :: (proc() -> (int) { return (1) })

main :: proc() {
	_ = (value)()
}
