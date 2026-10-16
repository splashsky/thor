package main
import "core:fmt"
U::union{int,string}
main::proc(){u:U=7;#no_type_assert x:=u.(int);#type_assert {x+=u.(int)};fmt.println(x)}
