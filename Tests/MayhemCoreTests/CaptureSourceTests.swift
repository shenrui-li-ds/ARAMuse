import Testing
@testable import MayhemCore

@Test func displayAcrossMatches() {
    final class Filter {}
    let filter = Filter()
    var source = CaptureSource.display(filter)
    for _ in 0..<2 {
        #expect(!source.canScan(.live, foreground: false, automatic: true, pending: false))
        #expect(source.canScan(.live, foreground: true, automatic: true, pending: false))
        #expect(!source.canScan(.manual, foreground: true, automatic: true, pending: false))
        #expect(!source.canScan(.live, foreground: true, automatic: false, pending: false))
        #expect(source.canScan(.live, foreground: true, automatic: false, pending: true))
        source = source.afterMatch(directAccess: false)
        #expect(source.filter === filter)
    }
}

@Test func endedWindowAndStoppedSharing() {
    let window = CaptureSource.window("old")
    #expect(window.afterMatch(directAccess: false).needsAccess)
    #expect(window.afterMatch(directAccess: true).filter == nil)
    let stopped = CaptureSource<String>.required.afterMatch(directAccess: true)
    #expect(stopped.needsAccess)
    #expect(!stopped.canScan(.live, foreground: true, automatic: true, pending: true))
    #expect(CaptureSource.display("A").afterMatch(directAccess: true).filter == "A")
}
