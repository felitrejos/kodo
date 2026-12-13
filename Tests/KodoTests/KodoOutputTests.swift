import Foundation
import Testing

@Suite(.timeLimit(.minutes(1)))
struct KodoOutputTests {
    @Test func cancelOnThePasswordPromptIsACancellation() {
        let error = KodoOutput.failure(fromPromptError: "0:76: execution error: User canceled. (-128)\n")
        #expect(error is CancellationError)
    }

    @Test func anyOtherPromptErrorIsAFailure() {
        let error = KodoOutput.failure(fromPromptError: "0:76: execution error: cp: /Library/Audio/Plug-Ins/HAL/Kodo.driver: Operation not permitted (1)\n")
        #expect(error as? KodoOutputError == .failed)
    }

    @Test func twoCopiesOfTheDriverEachReportTheirOwnVersion() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let installed = try driver(version: "1", in: folder.appending(path: "installed"))
        let bundled = try driver(version: "2", in: folder.appending(path: "bundled"))
        #expect(KodoOutput.version(at: installed) == "1")
        #expect(KodoOutput.version(at: bundled) == "2")
    }

    private func driver(version: String, in folder: URL) throws -> URL {
        let url = folder.appending(path: "Kodo.driver")
        let contents = url.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let factory = "26CFC3E7-7C9C-4D3D-B3AE-C4620E24EE8E"
        let info: NSDictionary = [
            "CFBundleIdentifier": "com.felipetrejos.kodo.driver",
            "CFBundlePackageType": "BNDL",
            "CFBundleVersion": version,
            "CFPlugInFactories": [factory: "KodoDriver_Create"],
            "CFPlugInTypes": ["443ABAB8-E7B3-491A-B985-BEB9187030DB": [factory]],
        ]
        try info.write(to: contents.appending(path: "Info.plist"))
        return url
    }
}
