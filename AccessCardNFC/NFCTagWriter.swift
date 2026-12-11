import Foundation
import CoreNFC

@MainActor
final class NFCTagWriter: NSObject, ObservableObject {
    @Published var isWriting = false
    @Published var statusMessage = ""
    @Published var errorMessage: String?
    @Published var writeSucceeded = false

    private var session: NFCTagReaderSession?
    private var messageToWrite: NFCNDEFMessage?

    func write(card: AccessCard) {
        guard NFCTagReaderSession.readingAvailable else {
            errorMessage = "当前设备不支持 NFC 写入"
            return
        }

        let text = "门禁卡: \(card.name)\n卡号: \(card.cardNumber)\nUID: \(card.uid)"
        let payload = NFCNDEFPayload.wellKnownTypeTextPayload(
            string: text,
            locale: Locale(identifier: "zh-CN")
        ) ?? NFCNDEFPayload(format: .nfcWellKnown, type: Data(), identifier: Data(), payload: Data(text.utf8))
        messageToWrite = NFCNDEFMessage(records: [payload])

        errorMessage = nil
        writeSucceeded = false
        statusMessage = "请将可写 NFC 标签贴近手机背面"
        session = NFCTagReaderSession(
            pollingOption: [.iso14443, .iso15693, .iso18092],
            delegate: self,
            queue: .main
        )
        session?.alertMessage = "贴近可写 NFC 标签以写入门禁信息"
        session?.begin()
        isWriting = true
    }

    func cancel() {
        session?.invalidate()
        session = nil
        isWriting = false
    }
}

extension NFCTagWriter: NFCTagReaderSessionDelegate {
    nonisolated func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        let nsError = error as NSError
        let isNFCError = nsError.domain == "NFCErrorDomain"
        let code = nsError.code
        Task { @MainActor in
            self.isWriting = false
            self.session = nil
            if self.writeSucceeded { return }

            if isNFCError {
                switch code {
                case 200:
                    self.statusMessage = "已取消写入"
                case 2:
                    self.errorMessage = "NFC 权限不足，请确认已开通付费开发者账号并在 Xcode 中启用 NFC Capability"
                    self.statusMessage = "写入失败"
                default:
                    self.errorMessage = "写入失败：\(nsError.localizedDescription)（错误码 \(code)）"
                    self.statusMessage = "写入失败"
                }
            } else {
                self.errorMessage = "写入失败：\(error.localizedDescription)"
                self.statusMessage = "写入失败"
            }
        }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        Task { @MainActor in
            guard let tag = tags.first, let message = self.messageToWrite else {
                session.invalidate()
                return
            }

            let ndefTag: NFCNDEFTag?
            switch tag {
            case .iso7816(let t): ndefTag = t
            case .miFare(let t): ndefTag = t
            case .feliCa(let t): ndefTag = t
            case .iso15693(let t): ndefTag = t
            @unknown default: ndefTag = nil
            }

            guard let ndefTag = ndefTag else {
                self.errorMessage = "该标签不支持 NDEF 写入"
                session.invalidate(errorMessage: "不支持的标签")
                return
            }

            session.connect(to: tag) { connectError in
                if let connectError = connectError {
                    Task { @MainActor in
                        self.errorMessage = connectError.localizedDescription
                        session.invalidate(errorMessage: "连接失败")
                    }
                    return
                }

                ndefTag.queryNDEFStatus { status, _, statusError in
                    if let statusError = statusError {
                        Task { @MainActor in
                            self.errorMessage = statusError.localizedDescription
                            session.invalidate(errorMessage: "查询标签失败")
                        }
                        return
                    }
                    guard status == .readWrite else {
                        Task { @MainActor in
                            self.errorMessage = "该标签不可写（可能是只读标签）"
                            session.invalidate(errorMessage: "标签不可写")
                        }
                        return
                    }

                    ndefTag.writeNDEF(message) { writeError in
                        Task { @MainActor in
                            if let writeError = writeError {
                                self.errorMessage = writeError.localizedDescription
                                session.invalidate(errorMessage: "写入失败")
                            } else {
                                self.writeSucceeded = true
                                self.statusMessage = "写入成功"
                                session.alertMessage = "写入成功"
                                session.invalidate()
                            }
                        }
                    }
                }
            }
        }
    }
}
