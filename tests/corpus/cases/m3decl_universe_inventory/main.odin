package p

check :: proc() {
	#assert(#defined(bool) && #defined(b8) && #defined(b16) && #defined(b32) && #defined(b64))
	#assert(#defined(i8) && #defined(u8) && #defined(byte) && #defined(i16) && #defined(u16) && #defined(i32) && #defined(u32) && #defined(i64) && #defined(u64))
	#assert(#defined(i128) && #defined(u128) && #defined(rune) && #defined(int) && #defined(uint) && #defined(uintptr))
	#assert(#defined(f16) && #defined(f32) && #defined(f64) && #defined(complex32) && #defined(complex64) && #defined(complex128))
	#assert(#defined(quaternion64) && #defined(quaternion128) && #defined(quaternion256) && #defined(rawptr) && #defined(string) && #defined(cstring) && #defined(string16) && #defined(cstring16) && #defined(any))
	#assert(size_of(typeid) == 8)
	#assert(#defined(i16le) && #defined(u16le) && #defined(i32le) && #defined(u32le) && #defined(i64le) && #defined(u64le) && #defined(i128le) && #defined(u128le))
	#assert(#defined(i16be) && #defined(u16be) && #defined(i32be) && #defined(u32be) && #defined(i64be) && #defined(u64be) && #defined(i128be) && #defined(u128be))
	#assert(#defined(f16le) && #defined(f32le) && #defined(f64le) && #defined(f16be) && #defined(f32be) && #defined(f64be))
	#assert(#defined(len) && #defined(cap) && #defined(size_of) && #defined(align_of) && #defined(offset_of) && #defined(offset_of_by_string))
	#assert(#defined(type_of) && #defined(type_info_of) && #defined(typeid_of) && #defined(swizzle) && #defined(complex) && #defined(quaternion))
	#assert(#defined(real) && #defined(imag) && #defined(jmag) && #defined(kmag) && #defined(conj) && #defined(expand_values) && #defined(expand_to_tuple) && #defined(compress_values))
	#assert(#defined(min) && #defined(max) && #defined(abs) && #defined(clamp) && #defined(soa_zip) && #defined(soa_unzip) && #defined(unreachable) && #defined(raw_data))
	#assert(#defined(ODIN_ARCH) && #defined(ODIN_ARCH_STRING) && #defined(ODIN_BEDROCK) && #defined(ODIN_BUILD_MODE) && #defined(ODIN_BUILD_PROJECT_NAME) && #defined(ODIN_COMPILE_TIMESTAMP))
	#assert(#defined(ODIN_DEBUG) && #defined(ODIN_DEFAULT_CALLING_CONVENTION) && #defined(ODIN_DEFAULT_TO_NIL_ALLOCATOR) && #defined(ODIN_DEFAULT_TO_PANIC_ALLOCATOR) && #defined(ODIN_DISABLE_ASSERT))
	#assert(#defined(ODIN_ENDIAN) && #defined(ODIN_ENDIAN_STRING) && #defined(ODIN_ERROR_POS_STYLE) && #defined(ODIN_FOREIGN_ERROR_PROCEDURES) && #defined(ODIN_MICROARCH_STRING) && #defined(ODIN_MINIMUM_OS_VERSION))
	#assert(#defined(ODIN_NO_BOUNDS_CHECK) && #defined(ODIN_NO_CRT) && #defined(ODIN_NO_ENTRY_POINT) && #defined(ODIN_NO_RTTI) && #defined(ODIN_NO_TYPE_ASSERT) && #defined(ODIN_OPTIMIZATION_MODE))
	#assert(#defined(ODIN_OS) && #defined(ODIN_OS_STRING) && #defined(ODIN_PLATFORM_SUBTARGET) && #defined(ODIN_ROOT) && #defined(ODIN_SANITIZER_FLAGS) && #defined(ODIN_TEST))
	#assert(#defined(ODIN_USE_SEPARATE_MODULES) && #defined(ODIN_VALGRIND_SUPPORT) && #defined(ODIN_VENDOR) && #defined(ODIN_VERSION) && #defined(ODIN_VERSION_HASH))
	#assert(#defined(ODIN_WINDOWS_SUBSYSTEM) && #defined(ODIN_WINDOWS_SUBSYSTEM_STRING) && #defined(__ODIN_LLVM_F16_SUPPORTED))
}
