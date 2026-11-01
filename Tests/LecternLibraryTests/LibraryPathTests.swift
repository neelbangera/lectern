import Testing
@testable import LecternLibrary

@Test func coursePathsUseTermAndCourseSlugs() {
    let course = demoCourse()
    #expect(LibraryPath.courseFolder(course) == "fall-2030/demo101")
    #expect(LibraryPath.courseIndex(course) == "fall-2030/demo101/README.md")
    #expect(LibraryPath.rootIndex == "README.md")
}

@Test func relativeLinksClimbOnlyAsFarAsNeeded() {
    #expect(
        LibraryPath.relative(from: "fall-2030/demo101/lectures/05-a.md", to: "fall-2030/demo101/slides/05-b.pdf")
            == "../slides/05-b.pdf"
    )
    #expect(
        LibraryPath.relative(from: "fall-2030/demo101/README.md", to: "fall-2030/demo101/lectures/05-a.md")
            == "lectures/05-a.md"
    )
    #expect(
        LibraryPath.relative(from: "README.md", to: "fall-2030/demo101/README.md")
            == "fall-2030/demo101/README.md"
    )
    #expect(
        LibraryPath.relative(from: "fall-2030/demo101/lectures/05-a.md", to: "spring-2031/demo201/README.md")
            == "../../../spring-2031/demo201/README.md"
    )
}
