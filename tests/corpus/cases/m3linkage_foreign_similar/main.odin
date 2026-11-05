package p

foreign {
	@(link_name="api") a :: proc(x: i32, p: ^i32) -> i64 ---
	@(link_name="api") b :: proc(x: u32, p: [^]u8) -> u64 ---
}
