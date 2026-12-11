import Foundation
import CoreNFC

@MainActor
final class NFCReader: NSObject, ObservableObject {
    @Published var isScanning = false
    @Published var scannedUID: String?
    @Published var errorMessage: String?
    @Published var statusMessage = "将门禁卡贴近手机背面"
    @Published var remainingSeconds = 30

    private var session: NFCTagReaderSession?
    private var timeoutTask: Task<Void, Never>?
    private var ignoreNextInvalidation = false

    var canScan: Bool {
        NFCTagReaderSession.readingAvailable
    }

    func startScanning() {
        guard canScan else {
            errorMessage = "当前设备不支持 NFC 读取"
            return
        }

        errorMessage = nil
        scannedUID = nil
        ignoreNextInvalidation = false
        statusMessage = "请将门禁卡贴近手机背面"
        remainingSeconds = 30

        guard let newSession = NFCTagReaderSession(
            pollingOption: [.iso14443, .iso15693, .iso18092],
            delegate: self,
            queue: .main
        ) else {
            errorMessage = "NFC 会话创建失败"
            return
        }

        newSession.alertMessage = "将门禁卡贴近手机背面"
        session = newSession
        newSession.begin()
        isScanning = true

        timeoutTask = Task { @MainActor in
            for _ in 0..<30 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard self.isScanning, self.session === newSession else { return }
                self.remainingSeconds -= 1
            }
            self.errorMessage = "读取超时（30 秒），请重试"
            self.statusMessage = "读取超时"
            self.ignoreNextInvalidation = true
            newSession.invalidate(errorMessage: "读取超时")
        }
    }

    func stopScanning() {
        ignoreNextInvalidation = true
        timeoutTask?.cancel()
        timeoutTask = nil
        session?.invalidate()
        session = nil
        isScanning = false
        statusMessage = "将门禁卡贴近手机背面"
    }
}

extension NFCReader: NFCTagReaderSessionDelegate {
    nonisolated func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        let nsError = error as NSError
        Task { @MainActor in
            self.timeoutTask?.cancel()
            self.timeoutTask = nil
            self.isScanning = false
            self.session = nil

            if self.ignoreNextInvalidation {
                self.ignoreNextInvalidation = false
                return
            }

            switch nsError.code {
            case 200:
                self.statusMessage = "将门禁卡贴近手机背面"
            case 201:
                self.errorMessage = "读取超时（30 秒），请重试"
                self.statusMessage = "读取超时"
            case 2:
                self.errorMessage = "NFC 权限不足（Missing required entitlement）。请在 Xcode → Signing & Capabilities 中确认已添加 'NFC Tag Reading'，且 Apple Developer 账号为付费账号，然后卸载 App 重新安装"
                self.statusMessage = "读取失败"
            case 203:
                self.errorMessage = "NFC 系统繁忙，请稍后重试"
                self.statusMessage = "读取失败"
            default:
                self.errorMessage = "读取失败：\(nsError.localizedDescription)（domain: \(nsError.domain), code: \(nsError.code)）"
                self.statusMessage = "读取失败"
            }
        }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard let tag = tags.first else { return }

        let identifier: Data
        switch tag {
        case .iso7816(let t): identifier = t.identifier
        case .miFare(let t): identifier = t.identifier
        case .feliCa(let t): identifier = t.currentIDm
        case .iso15693(let t): identifier = t.identifier
        @unknown default:
            Task { @MainActor in
                self.errorMessage = "不支持的卡类型"
                self.statusMessage = "读取失败"
                self.ignoreNextInvalidation = true
                session.invalidate(errorMessage: "不支持的卡类型")
            }
            return
        }

        let uid = identifier.map { String(format: "%02X", $0) }.joined()
        Task { @MainActor in
            self.timeoutTask?.cancel()
            self.timeoutTask = nil
            self.scannedUID = uid
            self.statusMessage = "读取成功"
            session.alertMessage = "读取成功"
            self.ignoreNextInvalidation = true
            session.invalidate()
        }
    }
}
