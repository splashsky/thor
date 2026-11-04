package p

Mode :: type_of(ODIN_BUILD_MODE)
#assert(int(Mode.Executable) == 0)
#assert(int(Mode.Dynamic) == 1)
#assert(int(Mode.Static) == 2)
#assert(int(Mode.Object) == 3)
#assert(int(Mode.Assembly) == 4)
#assert(int(Mode.LLVM_IR) == 5)
when ODIN_BUILD_MODE == .Executable { Selected :: true } else { Selected :: false }
when (ODIN_BUILD_MODE == .Executable) { Wrapped :: true } else { Wrapped :: false }
#assert(Selected && Wrapped)
