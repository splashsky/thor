package main

Base :: ODIN_OS == .Windows
Flag :: Base && #config(FEATURE, true)
Wrapped_Base :: (ODIN_OS == .Windows)
Wrapped_Flag :: ((Wrapped_Base) && (#config((OTHER_FEATURE), (true))))

when Flag && Flag {
	Chosen :: 1
}
when (Wrapped_Flag) && (Wrapped_Flag) {
	Wrapped_Chosen :: 2
}

main :: proc() {
	#assert(Chosen == 1 && Wrapped_Chosen == 2)
}
