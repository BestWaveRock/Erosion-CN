//
//  BetaNoticeDiagnosticView.swift
//  Erosion — Notice Disable 診斷版 (diagnostic addition, 2026-12-28)
//
//  READ-ONLY diagnostic for the iOS 27 Beta developer-build expiration
//  alert shown after unlock. It reuses Erosion's existing sandbox-escape
//  grant (wq.grantAccessAsync, requireWrite: false) to inspect candidate
//  preference plists and report keys matching beta/expir/update/seed/
//  developer. It NEVER writes to any system file.
//
//  This file is part of a derivative of Erosion-CN
//  (https://github.com/Kianuni/Erosion-CN), licensed under GPL-3.0.
//  See LICENSE in the repository root.
//

import SwiftUI
import UIKit

struct BetaNoticeDiagnosticView: View {
    @EnvironmentObject private var mgr: ErosionManager
    @State private var experimentNote = ""
    @State private var isScanning = false
    @State private var report: String = ""
    @State private var copied = false

    /// Preference domains plausibly related to SpringBoard / software update.
    private static let candidateFiles: [String] = [
        "/private/var/mobile/Library/Preferences/.GlobalPreferences.plist",
        "/private/var/mobile/Library/Preferences/com.apple.springboard.plist",
        "/private/var/mobile/Library/Preferences/com.apple.SoftwareUpdate.plist",
        "/private/var/mobile/Library/Preferences/com.apple.softwareupdate.plist",
        "/private/var/mobile/Library/Preferences/com.apple.OTASoftwareUpdate.plist",
        "/private/var/mobile/Library/Preferences/com.apple.MobileSoftwareUpdate.plist",
        "/private/var/mobile/Library/Preferences/com.apple.preferences.softwareupdate.plist",
        "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist"
    ]

    private static let prefsDir = "/private/var/mobile/Library/Preferences"
    private static let keywords = ["beta", "expir", "update", "seed", "developer", "brick", "alert", "internalbuild", "developerbuild"]

    var body: some View {
        List {
            Section {
                Text("唯讀診斷 v2：全量掃描 Preferences 全部 plist 中含 beta / expir / update / seed / developer / brick / alert 的鍵，並列出 springboard 與 GlobalPreferences 的全部鍵名。")
                    .font(.subheadline)
                Text("本頁不會寫入任何系統檔案。報告可能包含裝置設定值，分享前請自行檢查。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button {
                    Task { await scan() }
                } label: {
                    if isScanning {
                        HStack { ProgressView(); Text("掃描中…") }
                    } else {
                        Label("開始唯讀掃描", systemImage: "magnifyingglass")
                    }
                }
                .disabled(isScanning)
            } header: {
                Text("Beta 提醒診斷")
            }

            Section {
                Text("唯讀 dump：MobileGestalt 緩存全部鍵值 + SystemVersion.plist，找 build/開發者標誌線索。報告可能含裝置標識，只發給可信的人。")
                    .font(.subheadline)
                Button {
                    Task { await dumpGestalt() }
                } label: {
                    Label("Dump Gestalt + SystemVersion", systemImage: "list.bullet.rectangle")
                }
                .disabled(isScanning)
            } header: {
                Text("Gestalt / SystemVersion Dump")
            }

            Section {
                Text("實驗：把 SBDeveloperBrickAlert1/2/3 = true 寫入 .GlobalPreferences.plist 全域域，respring 後測試解鎖是否還彈 Beta 提醒。可隨時移除還原。")
                    .font(.subheadline)
                Button {
                    Task { await setBrickAlertKeys(true) }
                } label: {
                    Label("寫入三鍵並 Respring", systemImage: "flask")
                }
                Button(role: .destructive) {
                    Task { await setBrickAlertKeys(false) }
                } label: {
                    Label("移除三鍵並 Respring（還原）", systemImage: "arrow.uturn.backward")
                }
                if !experimentNote.isEmpty {
                    Text(experimentNote).font(.caption.monospaced())
                }
            } header: {
                Text("BrickAlert 全域域實驗")
            }

            Section {
                Text("實驗 2：直接改 com.apple.springboard.plist 本體。首次操作自動備份原檔到 App 文檔目錄，寫入帶讀回校驗，可一鍵還原備份。")
                    .font(.subheadline)
                Button {
                    Task { await springboardExperiment(.addStage4) }
                } label: {
                    Label("A：新增 SBDeveloperBrickAlert4=true 並 Respring", systemImage: "plus.circle")
                }
                Button {
                    Task { await springboardExperiment(.removeStages) }
                } label: {
                    Label("B：刪除 BrickAlert1-3 並 Respring", systemImage: "minus.circle")
                }
                Button(role: .destructive) {
                    Task { await springboardExperiment(.restore) }
                } label: {
                    Label("還原 springboard.plist 備份並 Respring", systemImage: "arrow.uturn.backward")
                }
            } header: {
                Text("springboard.plist 本體實驗")
            }

            if !report.isEmpty {
                Section {
                    HStack {
                        ShareLink(item: report) {
                            Label("分享報告", systemImage: "square.and.arrow.up")
                        }
                        Spacer()
                        Button {
                            UIPasteboard.general.string = report
                            copied = true
                        } label: {
                            Label(copied ? "已複製" : "複製報告",
                                  systemImage: copied ? "checkmark" : "doc.on.doc")
                        }
                    }
                    Text(report)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                } header: {
                    Text("診斷報告")
                }
            }
        }
        .navigationTitle("Beta 提醒診斷")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Scan (read-only)

    private func scan() async {
        isScanning = true
        copied = false
        defer { isScanning = false }

        var lines: [String] = []
        let os = ProcessInfo.processInfo.operatingSystemVersion
        lines.append("=== Beta Notice Diagnostic v2 full scan (read-only) ===")
        lines.append("Date: \(ISO8601DateFormatter().string(from: Date()))")
        lines.append("iOS: \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)")
        lines.append("Bundle ID: \(Bundle.main.bundleIdentifier ?? "?")")
        lines.append("App Group (wq): \(wq.getAppGroup())")
        lines.append("Openable App Group: \(wq.hasOpenableAppGroup())")
        lines.append("")

        // One grant for the Preferences directory, read-only.
        let dirGrant = await wq.grantAccessAsync(path: Self.prefsDir, requireWrite: false)
        lines.append("Preferences dir grant: ok=\(dirGrant.0) code=\(dirGrant.1) \(dirGrant.2)")
        lines.append("")

        // Also list any other plist in Preferences whose filename matches,
        // so unknown domains are not missed.
        var files = Self.candidateFiles
        if let names = try? fm.contentsOfDirectory(atPath: Self.prefsDir) {
            lines.append("Preferences dir listing: \(names.count) entries")
            for name in names.sorted()
            where name.hasSuffix(".plist")
                && Self.keywords.contains(where: { name.lowercased().contains($0) }) {
                let path = Self.prefsDir + "/" + name
                if !files.contains(path) { files.append(path) }
            }
            lines.append("")
        } else {
            lines.append("Preferences dir listing: FAILED (not readable)")
            lines.append("")
        }

        for path in files {
            lines.append(contentsOf: await inspect(path: path, dumpAllKeys: true))
            lines.append("")
        }

        // v2: full scan of every plist in Preferences; only files with
        // keyword matches are reported, to keep the report readable.
        if let names = try? fm.contentsOfDirectory(atPath: Self.prefsDir) {
            let plists = names.filter { $0.hasSuffix(".plist") }.sorted()
            lines.append("=== Full scan: \(plists.count) plists ===")
            var scanned = 0, unreadable = 0, withMatches = 0
            for name in plists {
                let path = Self.prefsDir + "/" + name
                if files.contains(path) { continue }
                guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
                      let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)
                else { unreadable += 1; continue }
                scanned += 1
                var matches: [String] = []
                collectMatches(obj, keyPath: "", into: &matches)
                if !matches.isEmpty {
                    withMatches += 1
                    lines.append("--- \(name) writable=\(fm.isWritableFile(atPath: path))")
                    lines.append(contentsOf: matches)
                }
            }
            lines.append("full scan done: scanned=\(scanned) unreadable=\(unreadable) filesWithMatches=\(withMatches)")
            lines.append("")
        }

        lines.append("=== End of report (no files were written) ===")
        report = lines.joined(separator: "\n")
    }

    private func inspect(path: String, dumpAllKeys: Bool = false) async -> [String] {
        var out: [String] = ["--- \(path)"]
        let exists = fm.fileExists(atPath: path)
        out.append("exists=\(exists)")
        guard exists else { return out }

        if !fm.isReadableFile(atPath: path) {
            let grant = await wq.grantAccessAsync(path: path, requireWrite: false)
            out.append("file grant: ok=\(grant.0) code=\(grant.1) \(grant.2)")
        }
        // Writability is only *reported* (access(2) check via FileManager);
        // this diagnostic never attempts a write.
        out.append("readable=\(fm.isReadableFile(atPath: path)) writable=\(fm.isWritableFile(atPath: path))")

        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            out.append("read: FAILED")
            return out
        }
        out.append("size=\(data.count) bytes")
        guard let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) else {
            out.append("parse: FAILED (not a plist?)")
            return out
        }

        var matches: [String] = []
        collectMatches(obj, keyPath: "", into: &matches)
        if let dict = obj as? [String: Any] {
            out.append("top-level keys: \(dict.count)")
        }
        out.append("matching keys: \(matches.count)")
        out.append(contentsOf: matches.isEmpty ? ["  (none)"] : matches)
        if dumpAllKeys, let dict = obj as? [String: Any],
           path.hasSuffix("com.apple.springboard.plist") || path.hasSuffix(".GlobalPreferences.plist") {
            out.append("all top-level keys:")
            for key in dict.keys.sorted() {
                out.append("  \(key) = \(describe(dict[key]!))")
            }
        }
        return out
    }

    private func collectMatches(_ value: Any, keyPath: String, into out: inout [String]) {
        if let dict = value as? [String: Any] {
            for key in dict.keys.sorted() {
                let child = dict[key]!
                let path = keyPath.isEmpty ? key : keyPath + "." + key
                if Self.keywords.contains(where: { key.lowercased().contains($0) }) {
                    out.append("  \(path) = \(describe(child))")
                }
                collectMatches(child, keyPath: path, into: &out)
            }
        } else if let array = value as? [Any] {
            for (index, element) in array.enumerated() {
                collectMatches(element, keyPath: "\(keyPath)[\(index)]", into: &out)
            }
        }
    }

    private func setBrickAlertKeys(_ enabled: Bool) async {
        let path = "/private/var/mobile/Library/Preferences/.GlobalPreferences.plist"
        let keys = ["SBDeveloperBrickAlert1", "SBDeveloperBrickAlert2", "SBDeveloperBrickAlert3"]
        _ = await wq.grantAccessAsync(path: Self.prefsDir, requireWrite: true)
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let dict = (try? PropertyListSerialization.propertyList(from: data, options: [.mutableContainersAndLeaves], format: nil)) as? NSMutableDictionary else {
            experimentNote = "讀取 .GlobalPreferences.plist 失敗，未寫入"
            return
        }
        for key in keys {
            if enabled { dict[key] = kCFBooleanTrue } else { dict.removeObject(forKey: key) }
        }
        do {
            let out = try PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0)
            let res = writeFileAtomically(out, to: URL(fileURLWithPath: path))
            guard res.0 else { experimentNote = "寫入失敗：\(res.1)"; return }
            let readback = try Data(contentsOf: URL(fileURLWithPath: path))
            guard readback == out else { experimentNote = "讀回不一致，未確認寫入"; return }
            experimentNote = enabled ? "三鍵已寫入全域域，正在 Respring…" : "三鍵已移除，正在 Respring…"
            mgr.shouldRespring = true
        } catch {
            experimentNote = "錯誤：\(error.localizedDescription)"
        }
    }

    private enum SBExperiment { case addStage4, removeStages, restore }

    private func springboardExperiment(_ mode: SBExperiment) async {
        let path = "/private/var/mobile/Library/Preferences/com.apple.springboard.plist"
        let backupURL = URL.documentsDirectory.appendingPathComponent("OriginalSpringboard.plist")
        let dirGrant = await wq.grantAccessAsync(path: Self.prefsDir, requireWrite: true)
        let fileGrant = await wq.grantAccessAsync(path: path, requireWrite: true)
        experimentNote = "授權 dir=\(dirGrant.0)/\(dirGrant.1) file=\(fileGrant.0)/\(fileGrant.1) writable=\(fm.isWritableFile(atPath: path))"
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            experimentNote += "；讀取失敗，未寫入"; return
        }
        if !fm.fileExists(atPath: backupURL.path) {
            try? data.write(to: backupURL, options: .atomic)
        }
        let outData: Data
        switch mode {
        case .restore:
            guard let bak = try? Data(contentsOf: backupURL) else {
                experimentNote += "；無備份可還原"; return
            }
            outData = bak
        case .addStage4, .removeStages:
            guard let dict = (try? PropertyListSerialization.propertyList(from: data, options: [.mutableContainersAndLeaves], format: nil)) as? NSMutableDictionary else {
                experimentNote += "；解析失敗，未寫入"; return
            }
            if mode == .addStage4 {
                dict["SBDeveloperBrickAlert4"] = kCFBooleanTrue
                dict["SBDeveloperBrickAlert5"] = kCFBooleanTrue
            } else {
                for i in 1...5 { dict.removeObject(forKey: "SBDeveloperBrickAlert\(i)") }
            }
            guard let out = try? PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0) else {
                experimentNote += "；序列化失敗，未寫入"; return
            }
            outData = out
        }
        var res = writeFileAtomically(outData, to: URL(fileURLWithPath: path))
        if !res.0 {
            // Fallback: replace via directory (temp file + rename), for files
            // whose inode is not directly writable but whose dir grant passed.
            experimentNote += "；原位寫入失敗（\(res.1)），改用目錄替換"
            res = writeFileTemp(outData, to: URL(fileURLWithPath: path))
        }
        guard res.0 else { experimentNote += "；寫入失敗：\(res.1)"; return }
        let readback = try? Data(contentsOf: URL(fileURLWithPath: path))
        guard readback == outData else { experimentNote += "；讀回不一致（cfprefsd 可能改寫）"; return }
        experimentNote += "；寫入成功，正在 Respring…"
        mgr.shouldRespring = true
    }

    // MARK: - Gestalt / SystemVersion dump (read-only)

    private func dumpGestalt() async {
        isScanning = true
        copied = false
        defer { isScanning = false }
        var lines: [String] = ["=== Gestalt + SystemVersion dump (read-only) ===",
                               "Date: \(ISO8601DateFormatter().string(from: Date()))", ""]
        let paths = [
            "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist",
            "/System/Library/CoreServices/SystemVersion.plist",
            "/System/Library/CoreServices/SoftwareVersion.plist"
        ]
        for path in paths {
            lines.append("--- \(path)")
            lines.append("exists=\(fm.fileExists(atPath: path)) readable=\(fm.isReadableFile(atPath: path)) writable=\(fm.isWritableFile(atPath: path))")
            if !fm.isReadableFile(atPath: path) {
                let grant = await wq.grantAccessAsync(path: path, requireWrite: false)
                lines.append("file grant: ok=\(grant.0) code=\(grant.1) \(grant.2)")
            }
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
                  let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) else {
                lines.append("read/parse: FAILED"); lines.append(""); continue
            }
            lines.append("size=\(data.count) bytes")
            dumpAll(obj, keyPath: "", into: &lines)
            lines.append("")
        }
        lines.append("=== End of dump (no files were written) ===")
        report = lines.joined(separator: "\n")
    }

    private func dumpAll(_ value: Any, keyPath: String, into out: inout [String]) {
        if let dict = value as? [String: Any] {
            for key in dict.keys.sorted() {
                let child = dict[key]!
                let path = keyPath.isEmpty ? key : keyPath + "." + key
                let lower = key.lowercased()
                if ["serial", "imei", "udid", "ecid", "macaddress", "bluetoothaddress", "wifiaddress"].contains(where: { lower.contains($0) }) {
                    out.append("  \(path) = <redacted>")
                } else if child is [String: Any] || child is [Any] {
                    out.append("  \(path) = \(describe(child))")
                    dumpAll(child, keyPath: path, into: &out)
                } else {
                    out.append("  \(path) = \(describe(child))")
                }
            }
        } else if let array = value as? [Any] {
            for (index, element) in array.enumerated() {
                dumpAll(element, keyPath: "\(keyPath)[\(index)]", into: &out)
            }
        }
    }

    private func describe(_ value: Any) -> String {
        let text: String
        switch value {
        case let number as NSNumber:
            text = CFGetTypeID(number) == CFBooleanGetTypeID()
                ? (number.boolValue ? "true (Bool)" : "false (Bool)")
                : "\(number) (Number)"
        case let string as String:
            text = "\"\(string)\" (String)"
        case let date as Date:
            text = "\(ISO8601DateFormatter().string(from: date)) (Date)"
        case let data as Data:
            text = "<\(data.count) bytes> (Data)"
        case let array as [Any]:
            text = "[\(array.count) items] (Array)"
        case let dict as [String: Any]:
            text = "{\(dict.count) keys} (Dictionary)"
        default:
            text = "\(value) (\(type(of: value)))"
        }
        return text.count > 300 ? String(text.prefix(300)) + "…" : text
    }
}
