package main
@(private="file", default_calling_convention="c", link_prefix="x_") foreign {
	@(link_name="x_a", require_results) a :: proc() -> int ---
	;
	local: int
}
foreign {
	when true {
		nested: int
	}
	visible: int
}
main :: proc() {}
