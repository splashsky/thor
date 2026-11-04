package p

#assert(int(ODIN_PLATFORM_SUBTARGET) == #config(EXPECT_SUBTARGET, 0))
#assert(int(type_of(ODIN_PLATFORM_SUBTARGET).Default) == 0)
#assert(int(type_of(ODIN_PLATFORM_SUBTARGET).iPhone) == 1)
#assert(int(type_of(ODIN_PLATFORM_SUBTARGET).iPhoneSimulator) == 2)
#assert(int(type_of(ODIN_PLATFORM_SUBTARGET).Android) == 3)
#assert(int(type_of(ODIN_PLATFORM_SUBTARGET).Playdate) == 4)
#assert(int(ODIN_ERROR_POS_STYLE) == #config(EXPECT_STYLE, 0))
when #config(EXPECT_UNIX, false) {
	#assert(ODIN_ERROR_POS_STYLE == .Unix)
} else {
	#assert(ODIN_ERROR_POS_STYLE == .Default)
}
