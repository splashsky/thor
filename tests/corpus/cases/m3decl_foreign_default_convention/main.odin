package p

@(default_calling_convention = 123) foreign {}
@(default_calling_convention = "bad") foreign {}
@(default_calling_convention = "") foreign {}
@(default_calling_convention = "c", default_calling_convention = "system") foreign {}
