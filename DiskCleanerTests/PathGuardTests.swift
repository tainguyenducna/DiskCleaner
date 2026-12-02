import Foundation
import Testing
@testable import DiskCleaner

@Suite("PathGuard")
struct PathGuardTests {
    @Test func allowsPathsInsideHome() throws {
        let home = try TempHome()
        let guardian = PathGuard(rules: home.rules(), home: home.path)
        #expect(guardian.isAllowed(home.url.appendingPathComponent("Library/Caches/foo")))
    }

    @Test func blocksHomeItselfAndOutside() throws {
        let home = try TempHome()
        let guardian = PathGuard(rules: home.rules(), home: home.path)
        #expect(!guardian.isAllowed(home.url))
        #expect(!guardian.isAllowed(URL(fileURLWithPath: "/")))
        #expect(!guardian.isAllowed(URL(fileURLWithPath: "/Applications/Xcode.app")))
    }

    @Test func blocksProtectedPathItsChildrenAndItsParents() throws {
        let home = try TempHome()
        let guardian = PathGuard(rules: home.rules(protected: ["Library/Keep"]), home: home.path)
        #expect(!guardian.isAllowed(home.url.appendingPathComponent("Library/Keep")))
        #expect(!guardian.isAllowed(home.url.appendingPathComponent("Library/Keep/inner")))
        // Deleting the parent would delete the protected folder too.
        #expect(!guardian.isAllowed(home.url.appendingPathComponent("Library")))
        #expect(guardian.isAllowed(home.url.appendingPathComponent("Library/Other")))
    }

    @Test func derivedDataIsAlwaysProtected() {
        let guardian = PathGuard(rules: .empty)
        let derivedData = URL(fileURLWithPath: "~/Library/Developer/Xcode/DerivedData/Foo".expandingTilde)
        #expect(!guardian.isAllowed(derivedData))
        #expect(!guardian.isAllowed(URL(fileURLWithPath: "~/Library/Developer/Xcode".expandingTilde)))
    }

    @Test func blocksSymlinkPointingIntoProtectedFolder() throws {
        let home = try TempHome()
        try home.make("Library/Keep/")
        let link = home.url.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: home.url.appendingPathComponent("Library/Keep"))
        let guardian = PathGuard(rules: home.rules(protected: ["Library/Keep"]), home: home.path)
        #expect(!guardian.isAllowed(link))
    }

    @Test func appBundleRules() throws {
        let home = try TempHome()
        let guardian = PathGuard(rules: home.rules(), home: home.path)
        let app = try home.make("Applications/Foo.app/")
        #expect(guardian.isAllowedAppBundle(app))
        // Not an .app, nested in another bundle, outside the Applications folders.
        #expect(!guardian.isAllowedAppBundle(try home.make("Applications/Foo/")))
        #expect(!guardian.isAllowedAppBundle(try home.make("Applications/Foo.app/Contents/Helper.app/")))
        #expect(!guardian.isAllowedAppBundle(try home.make("Desktop/Bar.app/")))
        // SIP-protected system apps.
        #expect(!guardian.isAllowedAppBundle(URL(fileURLWithPath: "/Applications/Safari.app")))
        #expect(!guardian.isAllowedAppBundle(URL(fileURLWithPath: "/System/Applications/Notes.app")))
    }
}
