package p

foreign { @(link_name="api") a :: proc(x: i32) --- }
@(link_name="api") b :: proc "c" (x: i32) {}
