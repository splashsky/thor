package main
f::proc(x:int,text:=#caller_expression(x)){_=text}
main::proc(){f(1+2)}
