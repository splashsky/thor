package p

Name :: "api"
@(link_name=(Name)) a :: (proc "c" (x: (i32)) {})
foreign { @(link_name=(Name)) b :: (proc(x: (i32)) ---) }
