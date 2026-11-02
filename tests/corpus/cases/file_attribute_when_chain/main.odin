package main
when true {
	@(private = "file") value :: 3
}
when false do @(private = "file") unused :: 4
@(private = "file") @require_results fn :: proc() -> int { return value }
main :: proc() { _ = fn() }
