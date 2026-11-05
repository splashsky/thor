package p

work :: (proc(#no_alias p: (^int), msg := (#caller_expression())) {_ = (p); _ = (msg)})
