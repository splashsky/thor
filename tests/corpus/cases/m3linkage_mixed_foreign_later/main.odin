package p

@(link_name="api") a :: proc "c" (x: i32) {}
foreign { @(link_name="api") b :: proc(x: i32) --- }
