import Foundation
import Testing
@testable import MayhemCore

@Test func preservesLegacyDataOnce() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appending(path:UUID().uuidString)
    let old = root.appending(path:"Frostline")
    let new = root.appending(path:"ARAMuse")
    try fm.createDirectory(at:old,withIntermediateDirectories:true)
    defer { try? fm.removeItem(at:root) }
    let id = UUID().uuidString
    let store = UserDefaults(suiteName:id)!
    defer { store.removePersistentDomain(forName:id) }
    store.set(70,forKey:"panelOpacity")
    let legacy: [String:Any] = ["panelOpacity":55,"NSWindow Frame FrostlinePanel":"frame","anvilHaste":[5,10]]
    func run() throws { try Migration.run(root:root, legacy:legacy, defaults:store) }
    let name = "offers-old.json"
    try Data([1]).write(to:old.appending(path:name))
    try fm.createDirectory(at:new,withIntermediateDirectories:true)
    try Data([2]).write(to:new.appending(path:name))
    #expect(throws: (any Error).self) { try run() }
    #expect(try Data(contentsOf:new.appending(path:name)) == Data([2]))
    try fm.removeItem(at:new)
    try run()
    #expect(try Data(contentsOf:new.appending(path:name)) == Data([1]))
    #expect(store.integer(forKey:"panelOpacity") == 70)
    #expect(store.string(forKey:"NSWindow Frame ARAMusePanel") == "frame")
    #expect(store.array(forKey:"anvilHaste") as? [Int] == [5,10])
    try Data([3]).write(to:new.appending(path:name))
    try run()
    #expect(try Data(contentsOf:new.appending(path:name)) == Data([3]))
    #expect(try Data(contentsOf:old.appending(path:name)) == Data([1]))
}
