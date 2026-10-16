package main
import "core:fmt"
E::enum{a,b,c}
main::proc(){e:=E.b;x:=7;#partial switch e {case .a:x=1};fmt.println(x)}
