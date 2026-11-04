package p

T :: type_of(ODIN_WINDOWS_SUBSYSTEM)
#assert(int(T.Unknown) == 0)
#assert(int(T.Boot_Application) == 1)
#assert(int(T.Console) == 2)
#assert(int(T.EFI_Application) == 3)
#assert(int(T.EFI_Boot_Service_Driver) == 4)
#assert(int(T.EFI_Rom) == 5)
#assert(int(T.EFI_Runtime_Driver) == 6)
#assert(int(T.Native) == 7)
#assert(int(T.Posix) == 8)
#assert(int(T.Windows) == 9)
#assert(int(T.Windows_CE) == 10)
#assert(int(ODIN_WINDOWS_SUBSYSTEM) == #config(EXPECT_SUBSYSTEM, 2))
when #config(EXPECT_UNKNOWN, false) {
	#assert(ODIN_WINDOWS_SUBSYSTEM_STRING == "")
} else {
	#assert((ODIN_WINDOWS_SUBSYSTEM_STRING == #config(EXPECT_SUBSYSTEM_STRING, "CONSOLE")))
}
