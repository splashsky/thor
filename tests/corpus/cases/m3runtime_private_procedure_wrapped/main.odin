package main

@(private = "file")
hidden :: (proc() {})
@(private = "file", require_results)
value :: (proc() -> (int) { return (1) })

main :: proc() {
	(hidden)()
	_ = (value)()
}
