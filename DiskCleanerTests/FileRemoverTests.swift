import Foundation
import Testing
@testable import DiskCleaner

@Suite("FileRemover")
struct FileRemoverTests {
    @Test func removesAllowedFile() async throws {
        let home = try TempHome()
        let file = try home.make("Library/Caches/com.foo/data")
        let remover = FileRemover(pathGuard: PathGuard(rules: home.rules(), home: home.path))
        try await remover.perform(.removePermanently(file.deletingLastPathComponent()))
        #expect(!FileManager.default.fileExists(atPath: file.deletingLastPathComponent().path))
    }

    @Test func refusesProtectedPathAndKeepsIt() async throws {
        let home = try TempHome()
        let file = try home.make("Library/Keep/data")
        let remover = FileRemover(pathGuard: PathGuard(rules: home.rules(protected: ["Library/Keep"]), home: home.path))
        await #expect(throws: RemovalError.self) {
            try await remover.perform(.removePermanently(file))
        }
        await #expect(throws: RemovalError.self) {
            try await remover.perform(.moveToTrash(file))
        }
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test func refusesAppOutsideApplications() async throws {
        let home = try TempHome()
        let app = try home.make("Desktop/Foo.app/")
        let remover = FileRemover(pathGuard: PathGuard(rules: home.rules(), home: home.path))
        await #expect(throws: RemovalError.self) {
            try await remover.perform(.trashApp(app))
        }
        #expect(FileManager.default.fileExists(atPath: app.path))
    }

    @Test func missingFileIsNotAnError() async throws {
        let home = try TempHome()
        let remover = FileRemover(pathGuard: PathGuard(rules: home.rules(), home: home.path))
        try await remover.perform(.removePermanently(home.url.appendingPathComponent("nope")))
    }

    @Test func emptyFolderKeepsTheFolder() async throws {
        let home = try TempHome()
        try home.make("Bin/a")
        try home.make("Bin/sub/b")
        let folder = home.url.appendingPathComponent("Bin")
        let remover = FileRemover(pathGuard: PathGuard(rules: home.rules(), home: home.path))
        try await remover.perform(.emptyFolder(folder))
        #expect(FileManager.default.fileExists(atPath: folder.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test func operationFlags() {
        let url = URL(fileURLWithPath: "/tmp/x")
        #expect(FileOperation.moveToTrash(url).goesToTrash)
        #expect(FileOperation.trashApp(url).goesToTrash)
        #expect(!FileOperation.removePermanently(url).goesToTrash)
        #expect(!FileOperation.emptyFolder(url).goesToTrash)
    }
}
