package p

work :: (proc(#no_alias p: (^int), cond: (bool), msg := (#caller_expression(cond))) {_ = (p); _ = (msg)})
