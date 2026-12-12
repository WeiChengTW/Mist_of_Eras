import Testing
@testable import MistCore

@Suite("StatFormat")
struct StatFormatTests {
    @Test func formatsStayShort() {
        #expect(StatFormat.area(83_000) == "83,000 m²")
        #expect(StatFormat.area(12_345_678) == "12.3 km²")
        #expect(StatFormat.count(277) == "277")
        #expect(StatFormat.count(1_234_567) == "123萬")
        #expect(StatFormat.footballFields(1_000) == nil)
        #expect(StatFormat.footballFields(83_000) == "相當於 12 座足球場")
        #expect(StatFormat.footballFields(20_000) == "相當於 2.8 座足球場")
    }
}
