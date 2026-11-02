import Foundation
import Testing
@testable import LecternApp

@Suite("OfferedSections")
struct OfferedSectionsTests {
    @Test("An empty record has no numbers for any course")
    func emptyRecordHasNoNumbers() {
        #expect(OfferedSections().numbers(courseID: 1) == nil)
    }

    @Test("A record survives a save and a reload, in sorted order")
    func recordSurvivesReload() {
        let throwaway = ThrowawayDefaults()
        defer { throwaway.remove() }
        var offered = OfferedSections()
        offered.record(["002", "001"], courseID: 1)
        offered.save(to: throwaway.defaults)
        #expect(OfferedSections(defaults: throwaway.defaults).numbers(courseID: 1) == ["001", "002"])
    }

    @Test("Recording adds to the numbers already offered, without repeats")
    func recordAddsWithoutRepeats() {
        var offered = OfferedSections()
        offered.record(["002"], courseID: 1)
        offered.record(["001", "002"], courseID: 1)
        #expect(offered.numbers(courseID: 1) == ["001", "002"])
    }

    @Test("Seeding starts a course with no record, and a second seed changes nothing")
    func seedOnlyStartsEmptyRecords() {
        var offered = OfferedSections()
        offered.seed(["001"], courseID: 1)
        offered.seed(["002"], courseID: 1)
        #expect(offered.numbers(courseID: 1) == ["001"])
    }

    @Test("Seeding with no sections still counts as a record, so later sections read as new")
    func seedingNoSectionsStillRecords() {
        var offered = OfferedSections()
        offered.seed([], courseID: 1)
        #expect(offered.numbers(courseID: 1) == [])
    }

    @Test("Courses keep separate records")
    func coursesKeepSeparateRecords() {
        var offered = OfferedSections()
        offered.record(["001"], courseID: 1)
        #expect(offered.numbers(courseID: 2) == nil)
    }

    @Test("A saved record that cannot be read loads as empty")
    func unreadableRecordLoadsEmpty() {
        let throwaway = ThrowawayDefaults()
        defer { throwaway.remove() }
        throwaway.defaults.set(Data("not json".utf8), forKey: OfferedSections.defaultsKey)
        #expect(OfferedSections(defaults: throwaway.defaults) == OfferedSections())
    }

    @Test("Nothing saved loads as empty")
    func missingRecordLoadsEmpty() {
        let throwaway = ThrowawayDefaults()
        defer { throwaway.remove() }
        #expect(OfferedSections(defaults: throwaway.defaults) == OfferedSections())
    }
}
