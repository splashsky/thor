package p

Name :: "api"
foreign {
	@(link_name=(Name)) a :: (proc(x: (i32)) ---)
	@(link_name=(Name)) b :: (proc(x, y: (i32)) ---)
}
