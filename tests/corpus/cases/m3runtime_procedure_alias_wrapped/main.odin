package main

@require_results
original :: proc() -> (int) { return (1) }
alias :: (original)

main :: proc() {
	_ = (alias)()
}
