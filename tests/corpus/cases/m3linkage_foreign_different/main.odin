package p

foreign {
	@(link_name="api") a :: proc(x: i32) ---
	@(link_name="api") b :: proc(x, y: i32) ---
}
