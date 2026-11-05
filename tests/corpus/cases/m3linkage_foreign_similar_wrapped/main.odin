package p

Name :: "api"
foreign {
	@(link_name=(Name)) a :: (proc(x: (i32), p: (^i32)) -> (i64) ---)
	@(link_name=(Name)) b :: (proc(x: (u32), p: ([^]u8)) -> (u64) ---)
}
