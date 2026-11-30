import Foundation
import DomainModels
import Networking

enum PhoneClipboardCopy {
    static func copy(files: [URL], adb: ADB, serial: String, dex: URL) -> Int {
        do {
            let folder = PhoneClipboardPlan.folder
            _ = try adb.run(["-s", serial, "shell", PhoneClipboardPlan.removeFolderCommand + "; mkdir -p " + PhoneTransfer.shellQuoted(folder)], timeout: 10)
            var items: [(uri: String, mime: String)] = []
            for (index, file) in files.enumerated() {
                let name = PhoneClipboardPlan.phoneName(file.lastPathComponent, index: index)
                let path = "\(folder)/\(name)"
                _ = try adb.run(["-s", serial, "push", file.path, path], timeout: 600)
                _ = try? adb.run(["-s", serial, "shell", PhoneTransfer.scanCommand(forPhonePath: path)], timeout: 10)
                var id: Int?
                for _ in 0..<10 where id == nil {
                    let out = (try? adb.run(["-s", serial, "shell", PhoneClipboardPlan.queryCommand(forPhonePath: path)], timeout: 8)) ?? Data()
                    id = PhoneClipboardPlan.mediaID(inQueryOutput: String(decoding: out, as: UTF8.self))
                    if id == nil { Thread.sleep(forTimeInterval: 0.2) }
                }
                guard let id else { throw NSError(domain: "BenzMirror", code: 1) }
                items.append((PhoneClipboardPlan.contentURI(forMediaID: id), PhoneClipboardPlan.mimeType(forFileNamed: file.lastPathComponent)))
            }
            _ = try adb.run(["-s", serial, "push", dex.path, PhoneClipboardPlan.helperPath], timeout: 20)
            let out = try adb.run(["-s", serial, "shell", PhoneClipboardPlan.helperCommand(items: items)], timeout: 15)
            return String(decoding: out, as: UTF8.self).hasPrefix("ok") ? items.count : 0
        } catch {
            return 0
        }
    }
}
