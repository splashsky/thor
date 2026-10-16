package main
E::enum{a,b}
f::proc(e:E)->int{#partial switch e {case .a:return 1;case .b:return 2}}
main::proc(){}
