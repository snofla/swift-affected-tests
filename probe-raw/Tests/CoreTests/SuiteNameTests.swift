import Testing

@Suite struct `init` { @Test func a() {} }
@Suite struct `1st suite` { @Test func a() {} }
@Suite struct `a-b` { @Test func a() {} }
enum Outer { @Suite struct `self` { @Test func a() {} } }
