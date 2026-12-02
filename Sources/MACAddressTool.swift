import AppKit
import CoreWLAN
import Foundation
import SwiftUI

struct NetworkInterface: Identifiable, Hashable {
    let name: String
    let device: String
    var id: String { device }
    var isWiFi: Bool { name == "Wi-Fi" || name == "AirPort" }
}

struct RestorePoint: Codable {
    let device: String
    let name: String
    let address: String
}

enum ToolError: LocalizedError {
    case command(String)
    case missingAddress

    var errorDescription: String? {
        switch self {
        case .command(let message): return message
        case .missingAddress: return "无法读取所选网卡的 MAC 地址。"
        }
    }
}

enum SystemTools {
    static func run(_ executable: String, arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let output = Pipe()
        let error = Pipe()
        process.standardOutput = output
        process.standardError = error
        let finished = DispatchSemaphore(value: 0)
        let completion = Once()
        process.terminationHandler = { _ in
            completion.run { finished.signal() }
        }
        try process.run()
        if !process.isRunning {
            completion.run { finished.signal() }
        }
        // waitUntilExit on the main thread runs the AppKit run loop. During the
        // first SwiftUI update that re-enters the view graph and aborts the app.
        finished.wait()
        let stdout = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let stderr = String(decoding: error.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        guard process.terminationStatus == 0 else {
            let text = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw ToolError.command(text.isEmpty ? "操作未完成。" : text)
        }
        return stdout
    }

    static func interfaces() throws -> [NetworkInterface] {
        let output = try run("/usr/sbin/networksetup", arguments: ["-listallhardwareports"])
        var result: [NetworkInterface] = []
        var name: String?
        for line in output.components(separatedBy: .newlines) {
            if line.hasPrefix("Hardware Port: ") {
                name = String(line.dropFirst("Hardware Port: ".count))
            } else if line.hasPrefix("Device: "), let name {
                let device = String(line.dropFirst("Device: ".count))
                if device.range(of: #"^en[0-9]+$"#, options: .regularExpression) != nil {
                    result.append(NetworkInterface(name: name, device: device))
                }
            }
        }
        return result
    }

    static func currentAddress(_ device: String) throws -> String {
        let output = try run("/sbin/ifconfig", arguments: [device])
        for line in output.components(separatedBy: .newlines) {
            let fields = line.split(whereSeparator: \.isWhitespace)
            if fields.count >= 2 && fields[0] == "ether" {
                return String(fields[1]).lowercased()
            }
        }
        throw ToolError.missingAddress
    }

    static func validAddress(_ input: String) -> String? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard value.range(of: #"^([0-9a-f]{2}:){5}[0-9a-f]{2}$"#, options: .regularExpression) != nil,
              let first = UInt8(value.prefix(2), radix: 16),
              first & 1 == 0,
              value != "00:00:00:00:00:00" else { return nil }
        return value
    }

    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func changeAddress(device: NetworkInterface, address: String) throws {
        guard device.device.range(of: #"^en[0-9]+$"#, options: .regularExpression) != nil,
              let address = validAddress(address) else {
            throw ToolError.command("网卡或 MAC 地址无效。")
        }
        guard let executable = Bundle.main.executablePath else {
            throw ToolError.command("无法找到程序文件。")
        }
        var command = ""
        if device.isWiFi {
            command += "\(shellQuote(executable)) --disconnect \(shellQuote(device.device)) && "
        }
        command += "/sbin/ifconfig \(shellQuote(device.device)) ether \(shellQuote(address))"
        let script = """
        on run argv
            do shell script (item 1 of argv) with administrator privileges
        end run
        """
        _ = try run("/usr/bin/osascript", arguments: ["-e", script, command])
        let actual = try currentAddress(device.device)
        guard actual == address else {
            throw ToolError.command("系统显示的地址为 \(actual)，与请求的地址不同。")
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var interfaces: [NetworkInterface] = []
    @Published var selectedDevice = ""
    @Published var currentAddress = "读取中…"
    @Published var inputAddress = ""
    @Published var restorePoint: RestorePoint?
    @Published var busy = false
    @Published var message = ""
    private let restoreKey = "MACAddressTool.restorePoint"

    init() {
        if let data = UserDefaults.standard.data(forKey: restoreKey) {
            restorePoint = try? JSONDecoder().decode(RestorePoint.self, from: data)
        }
    }

    var selectedInterface: NetworkInterface? {
        interfaces.first { $0.device == selectedDevice }
    }

    func refreshInterfaces() {
        do {
            interfaces = try SystemTools.interfaces()
            if let restorePoint {
                selectedDevice = restorePoint.device
            } else if !interfaces.contains(where: { $0.device == selectedDevice }) {
                selectedDevice = interfaces.first(where: \.isWiFi)?.device ?? interfaces.first?.device ?? ""
            }
            refreshAddress()
        } catch {
            message = error.localizedDescription
        }
    }

    func refreshAddress() {
        guard !selectedDevice.isEmpty else {
            currentAddress = "未找到网卡"
            return
        }
        do {
            currentAddress = try SystemTools.currentAddress(selectedDevice)
        } catch {
            currentAddress = "不可用"
            message = error.localizedDescription
        }
    }

    private func saveRestorePoint(_ point: RestorePoint?) {
        restorePoint = point
        if let point, let data = try? JSONEncoder().encode(point) {
            UserDefaults.standard.set(data, forKey: restoreKey)
        } else {
            UserDefaults.standard.removeObject(forKey: restoreKey)
        }
        UserDefaults.standard.synchronize()
    }

    func apply() {
        guard let interface = selectedInterface else { return }
        guard let address = SystemTools.validAddress(inputAddress) else {
            message = "请输入有效的单播 MAC 地址，例如 02:11:22:33:44:55。"
            return
        }
        do {
            let previous = try SystemTools.currentAddress(interface.device)
            guard previous != address else {
                message = "该地址已经在使用。"
                return
            }
            if restorePoint == nil {
                saveRestorePoint(RestorePoint(device: interface.device, name: interface.name, address: previous))
            }
            execute(interface: interface, address: address, restoring: false)
        } catch {
            message = error.localizedDescription
        }
    }

    func restore() {
        guard let point = restorePoint else { return }
        let interface = interfaces.first { $0.device == point.device }
            ?? NetworkInterface(name: point.name, device: point.device)
        execute(interface: interface, address: point.address, restoring: true)
    }

    private func execute(interface: NetworkInterface, address: String, restoring: Bool) {
        busy = true
        message = ""
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try SystemTools.changeAddress(device: interface, address: address) }
            let actual = try? SystemTools.currentAddress(interface.device)
            DispatchQueue.main.async {
                self.busy = false
                self.refreshAddress()
                switch result {
                case .success:
                    if restoring {
                        self.saveRestorePoint(nil)
                        self.message = "已恢复应用前的地址。"
                    } else {
                        self.message = "地址已应用。"
                    }
                case .failure(let error):
                    if !restoring, let point = self.restorePoint, actual == point.address {
                        self.saveRestorePoint(nil)
                    }
                    let text = error.localizedDescription
                    self.message = text.contains("-128") ? "已取消管理员授权。" : "操作未完成：\(text)"
                }
            }
        }
    }
}

struct ContentView: View {
    @StateObject private var model = AppModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "network")
                    .font(.system(size: 24))
                    .foregroundStyle(.tint)
                    .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 3) {
                    Text("MAC 地址工具").font(.title2.weight(.semibold))
                }
                Spacer()
                Button {
                    model.refreshInterfaces()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("刷新网卡和当前地址")
                .disabled(model.busy)
            }

            Form {
                Picker("网卡", selection: $model.selectedDevice) {
                    ForEach(model.interfaces) { interface in
                        Text("\(interface.name)  (\(interface.device))").tag(interface.device)
                    }
                }
                .disabled(model.busy || model.restorePoint != nil)
                .onChange(of: model.selectedDevice) { _, _ in model.refreshAddress() }

                LabeledContent("当前地址") {
                    Text(model.currentAddress).font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                }
                TextField("新地址", text: $model.inputAddress, prompt: Text("02:11:22:33:44:55"))
                    .font(.system(.body, design: .monospaced))
                    .disabled(model.busy)
                    .onChange(of: model.inputAddress) { _, _ in
                        model.message = ""
                    }
                if let point = model.restorePoint {
                    LabeledContent("恢复地址") {
                        Text(point.address).font(.system(.body, design: .monospaced))
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(height: model.restorePoint == nil ? 150 : 185)

            if model.selectedInterface?.isWiFi == true {
                Label("更改地址时 Wi-Fi 会断开。", systemImage: "wifi.exclamationmark")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if !model.message.isEmpty {
                Text(model.message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }

            HStack {
                if model.busy { ProgressView().controlSize(.small) }
                Spacer()
                Button("恢复原地址") { model.restore() }
                    .disabled(model.busy || model.restorePoint == nil)
                Button("应用") { model.apply() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.busy || model.selectedInterface == nil || model.inputAddress.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
        .task { model.refreshInterfaces() }
    }
}

private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var fired = false

    func run(_ body: () -> Void) {
        lock.lock()
        defer { lock.unlock() }
        guard !fired else { return }
        fired = true
        body()
    }
}

@main
struct MACAddressToolApp: App {
    init() {
        let arguments = CommandLine.arguments
        if arguments.count == 3 && arguments[1] == "--disconnect" {
            let device = arguments[2]
            guard device.range(of: #"^en[0-9]+$"#, options: .regularExpression) != nil,
                  let interface = CWWiFiClient.shared().interface(withName: device) else {
                fputs("Cannot access the Wi-Fi interface.\n", stderr)
                exit(1)
            }
            interface.disassociate()
            exit(0)
        }
        if arguments.count == 2 && arguments[1] == "--self-test" {
            let cases: [(String, String?)] = [
                (" F4:81:C4:A5:4B:1C ", "f4:81:c4:a5:4b:1c"),
                ("02:11:22:33:44:55", "02:11:22:33:44:55"),
                ("01:11:22:33:44:55", nil),
                ("00:00:00:00:00:00", nil),
                ("02:11:22:33:44", nil),
                ("02:11:22:33:44:55;id", nil)
            ]
            guard cases.allSatisfy({ SystemTools.validAddress($0.0) == $0.1 }),
                  SystemTools.shellQuote("a'b") == "'a'\\''b'" else {
                fputs("Self-test failed.\n", stderr)
                exit(1)
            }
            print("Validation and shell quoting passed.")
            exit(0)
        }
    }

    var body: some Scene {
        Window("MAC 地址工具", id: "main") {
            ContentView()
        }
        .windowResizability(.contentSize)
    }
}
