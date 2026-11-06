import Foundation
import Testing
@testable import LecternApp

@Suite("Course colours")
struct CourseColorTests {
    @Test("New courses get the first unused colour, and saved ones stay")
    func assignsUnused() {
        let colors = CourseColor.assigned(saved: [7: .orange], courseIDs: [7, 3, 9])
        #expect(colors == [7: .orange, 3: .green, 9: .purple])
    }

    @Test("A chosen colour is skipped for the next new course")
    func skipsChosen() {
        let colors = CourseColor.assigned(saved: [1: .green], courseIDs: [1, 2])
        #expect(colors[2] == .orange)
    }

    @Test("Colours go in order, and repeat once every one is used")
    func wrapsAround() {
        let count = CourseColor.allCases.count
        let colors = CourseColor.assigned(saved: [:], courseIDs: Array(1...count + 1))
        #expect(colors[6] == .yellow)
        #expect(colors[7] == .lightBlue)
        #expect(colors[count + 1] == .orange)
    }

    @Test("Colours survive saving and loading; unknown names are dropped")
    func savesAndLoads() {
        let throwaway = ThrowawayDefaults()
        defer { throwaway.remove() }
        CourseColor.save([4: .teal, 5: .pink], to: throwaway.defaults)
        #expect(CourseColor.load(from: throwaway.defaults) == [4: .teal, 5: .pink])
        throwaway.defaults.set(["6": "violet", "x": "teal"], forKey: CourseColor.defaultsKey)
        #expect(CourseColor.load(from: throwaway.defaults).isEmpty)
    }
}
