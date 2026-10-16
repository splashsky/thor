package main
import "core:fmt"
foreign {when true {@(link_name="external_f") f::proc() ---} else {x:int=missing()}}
main::proc(){fmt.println(17)}
