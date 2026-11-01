import Testing
@testable import LecternLibrary

@Test func slugsAreLowercaseASCIIAndHyphenated() {
    #expect(LibrarySlug.make("Graph Walks: BFS and DFS") == "graph-walks-bfs-and-dfs")
    #expect(LibrarySlug.make("  Café Ünïcode!! 2030 ") == "cafe-unicode-2030")
    #expect(LibrarySlug.make("C++ & Go") == "c-go")
    #expect(LibrarySlug.make("--Warm-Up--") == "warm-up")
}

@Test func textWithoutLettersOrDigitsBecomesUntitled() {
    #expect(LibrarySlug.make("") == "untitled")
    #expect(LibrarySlug.make("?!") == "untitled")
}
