package p

when false { @(link_name="api") excluded :: proc() {} }
@(private="file", link_name="api") f :: proc() {}
