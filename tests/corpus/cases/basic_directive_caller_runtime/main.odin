package main
import "core:fmt"
f::proc(x:int,loc:=#caller_location,text:=#caller_expression(x)){fmt.println(loc.line,text)}
main::proc(){f(1+2)}
