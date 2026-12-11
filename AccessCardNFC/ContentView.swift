import SwiftUI
import CoreImage.CIFilterBuiltins

struct ContentView: View {
    var body: some View {
        TabView {
            CardListView()
                .tabItem { Label("卡包", systemImage: "wallet.pass") }

            NFCScanView()
                .tabItem { Label("读卡", systemImage: "wave.3.right") }

            InfoView()
                .tabItem { Label("说明", systemImage: "info.circle") }
        }
        .tint(.blue)
    }
}

// MARK: - 卡包列表
struct CardListView: View {
    @EnvironmentObject private var store: CardStore
    @State private var showAddSheet = false
    @State private var draftCard = AccessCard()

    var body: some View {
        NavigationStack {
            Group {
                if store.cards.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "wallet.pass")
                            .font(.system(size: 64))
                            .foregroundStyle(.blue.opacity(0.6))
                        Text("还没有门禁卡")
                            .font(.title2.bold())
                        Text("点击右上角添加，或前往「读卡」\n用 NFC 读取实体门禁卡")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                } else {
                    List {
                        ForEach(store.cards) { card in
                            NavigationLink(value: card) {
                                CardRow(card: card)
                            }
                        }
                        .onDelete { store.delete(at: $0) }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("门禁卡包")
            .toolbar {
                Button {
                    draftCard = AccessCard()
                    showAddSheet = true
                } label: {
                    Image(systemName: "plus")
                }
            }
            .sheet(isPresented: $showAddSheet) {
                CardEditView(card: $draftCard) { saved in
                    store.add(saved)
                }
            }
            .navigationDestination(for: AccessCard.self) { card in
                CardDetailView(card: card)
            }
        }
    }
}

struct CardRow: View {
    let card: AccessCard

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 48, height: 48)
                Image(systemName: "door.left.hand.closed")
                    .foregroundColor(.white)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(card.name.isEmpty ? "未命名门禁卡" : card.name)
                    .font(.headline)
                Text(card.uid.isEmpty ? "未读取 UID" : "UID: \(card.uid)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if !card.location.isEmpty {
                Text(card.location)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - 添加/编辑卡片
struct CardEditView: View {
    @Binding var card: AccessCard
    let onSave: (AccessCard) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("卡片名称（如：公司大门）", text: $card.name)
                    TextField("卡号", text: $card.cardNumber)
                    TextField("位置 / 备注", text: $card.location)
                }
                Section("NFC 信息") {
                    TextField("UID（十六进制，可从读卡获取）", text: $card.uid)
                        .font(.system(.body, design: .monospaced))
                    TextField("补充说明", text: $card.note)
                }
            }
            .navigationTitle("添加门禁卡")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(card)
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - NFC 读卡
struct NFCScanView: View {
    @StateObject private var reader = NFCReader()
    @EnvironmentObject private var store: CardStore
    @State private var showSaveSheet = false
    @State private var draftCard = AccessCard()

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(reader.isScanning ? Color.blue.opacity(0.15) : Color.gray.opacity(0.1))
                        .frame(width: 180, height: 180)
                    Image(systemName: "wave.3.right")
                        .font(.system(size: 72))
                        .foregroundColor(reader.isScanning ? .blue : .gray)
                }

                Text(reader.isScanning ? "正在读取 NFC 标签…" : "读取实体门禁卡")
                    .font(.title2.bold())

                Text(reader.statusMessage)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)

                if reader.isScanning {
                    Text("\(reader.remainingSeconds) 秒后超时")
                        .font(.caption)
                        .foregroundColor(.orange)
                        .monospacedDigit()
                }

                if let uid = reader.scannedUID {
                    VStack(spacing: 8) {
                        Text("读取到的 UID")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text(uid)
                            .font(.system(.title3, design: .monospaced, weight: .bold))
                            .textSelection(.enabled)
                        Button {
                            draftCard = AccessCard(name: "新门禁卡", uid: uid)
                            showSaveSheet = true
                        } label: {
                            Label("保存为门禁卡", systemImage: "square.and.arrow.down")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .padding(.horizontal, 40)
                    }
                }

                if let error = reader.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                }

                Spacer()

                if reader.isScanning {
                    Button("停止读取") { reader.stopScanning() }
                        .buttonStyle(.bordered)
                } else {
                    Button {
                        reader.startScanning()
                    } label: {
                        Label("开始读卡", systemImage: "wave.3.right")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!reader.canScan)
                    .padding(.horizontal, 40)
                }

                if !reader.canScan {
                    Text("当前设备不支持 NFC 读取")
                        .font(.caption)
                        .foregroundColor(.red)
                }

                Spacer()
            }
            .padding()
            .navigationTitle("读卡")
            .sheet(isPresented: $showSaveSheet) {
                CardEditView(card: $draftCard) { saved in
                    store.add(saved)
                }
            }
        }
    }
}

// MARK: - 卡片详情
struct CardDetailView: View {
    @EnvironmentObject private var store: CardStore
    let card: AccessCard
    @StateObject private var writer = NFCTagWriter()
    @State private var showWriteSheet = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 20)
                        .fill(LinearGradient(
                            colors: [.blue, .indigo, .purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(height: 200)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(card.name.isEmpty ? "未命名门禁卡" : card.name)
                            .font(.title.bold())
                            .foregroundColor(.white)
                        Spacer()
                        Text(card.uid.isEmpty ? "无 UID" : card.uid)
                            .font(.system(.title3, design: .monospaced))
                            .foregroundColor(.white.opacity(0.9))
                    }
                    .padding(24)
                }
                .shadow(radius: 8, y: 4)

                VStack(alignment: .leading, spacing: 12) {
                    InfoRow(title: "卡号", value: card.cardNumber)
                    InfoRow(title: "位置", value: card.location)
                    InfoRow(title: "备注", value: card.note)
                    InfoRow(title: "添加时间", value: card.createdAt.formatted(date: .abbreviated, time: .shortened))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color(.secondarySystemBackground))
                .cornerRadius(16)

                if let qrImage = generateQRCode(from: "ACCESS|\(card.uid)|\(card.cardNumber)") {
                    VStack(spacing: 12) {
                        Text("二维码凭证")
                            .font(.headline)
                        Image(uiImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 180, height: 180)
                            .padding()
                            .background(.white)
                            .cornerRadius(12)
                        Text("部分门禁系统支持扫码通行")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Button {
                    showWriteSheet = true
                } label: {
                    Label("写入可写 NFC 标签", systemImage: "square.and.pencil")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)

                Button(role: .destructive) {
                    store.delete(card)
                } label: {
                    Label("删除此卡", systemImage: "trash")
                }
            }
            .padding()
        }
        .navigationTitle("卡片详情")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showWriteSheet) {
            NFCWriteSheet(card: card, writer: writer)
        }
    }

    private func generateQRCode(from string: String) -> UIImage? {
        let data = string.data(using: .utf8)
        let filter = CIFilter(name: "CIQRCodeGenerator")
        filter?.setValue(data, forKey: "inputMessage")
        filter?.setValue("M", forKey: "inputCorrectionLevel")
        guard let ciImage = filter?.outputImage else { return nil }
        let scaled = ciImage.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        return UIImage(ciImage: scaled)
    }
}

struct InfoRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title)
                .foregroundColor(.secondary)
            Spacer()
            Text(value.isEmpty ? "—" : value)
                .multilineTextAlignment(.trailing)
        }
    }
}

// MARK: - 写入 NFC 标签弹窗
struct NFCWriteSheet: View {
    let card: AccessCard
    @ObservedObject var writer: NFCTagWriter
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "wave.3.right")
                .font(.system(size: 48))
                .foregroundColor(.blue)

            Text("写入 NFC 标签")
                .font(.title2.bold())

            Text(writer.statusMessage.isEmpty ? "请将可写的 NFC 标签贴近手机背面" : writer.statusMessage)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            if let error = writer.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
            }

            if writer.writeSucceeded {
                Label("写入成功", systemImage: "checkmark.circle.fill")
                    .foregroundColor(.green)
                    .font(.headline)
            }

            HStack(spacing: 16) {
                Button("取消") {
                    writer.cancel()
                    dismiss()
                }
                .buttonStyle(.bordered)

                Button("开始写入") {
                    writer.write(card: card)
                }
                .buttonStyle(.borderedProminent)
                .disabled(writer.isWriting)
            }

            Text("仅支持可写的 NDEF 标签（如 NTAG213/215/216）\n普通门禁卡无法被覆盖写入")
                .font(.caption2)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .presentationDetents([.medium])
    }
}

// MARK: - 说明页
struct InfoView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("关于手机刷门禁", systemImage: "info.circle.fill")
                            .font(.title2.bold())
                            .foregroundColor(.blue)
                        Text("重要说明")
                            .font(.headline)
                    }

                    InfoBlock(title: "iPhone 不能直接模拟门禁卡",
                              detail: "iOS 的 NFC 主要用于读取标签，不能把手机变成一张门禁卡去刷门禁读卡器。Apple Wallet 只支持与官方合作的门禁卡（如酒店钥匙、Home Key）。")

                    InfoBlock(title: "本 App 可以做什么", detail: """
                    1. 用 NFC 读取实体门禁卡的 UID 等信息并保存在手机上
                    2. 将卡号、UID 等信息写入可写的 NFC 标签（需另购空白标签）
                    3. 生成二维码凭证，供支持扫码的门禁系统使用
                    4. 集中管理多张门禁卡的信息
                    """)

                    InfoBlock(title: "如何用手机\"刷\"门禁", detail: """
                    如果门禁系统支持扫码：打开本 App 展示二维码即可。
                    如果门禁系统只认 IC 卡：可尝试将信息写入可写 NFC 标签，再把标签贴在手机背面使用（成功率取决于门禁系统是否只校验 NDEF 内容）。
                    最可靠的方式：联系物业将您的门禁权限绑定到 Apple Wallet 或官方 App。
                    """)

                    InfoBlock(title: "安全提示", detail: "门禁卡信息仅存储在本地设备，不会上传。请勿将卡片信息分享给他人。")

                    VStack(alignment: .leading, spacing: 8) {
                        Label("法律条款", systemImage: "doc.text")
                            .font(.headline)

                        NavigationLink {
                            LegalDocumentView(title: "隐私政策", fileName: "PrivacyPolicy")
                        } label: {
                            HStack {
                                Text("隐私政策")
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundColor(.secondary)
                                    .font(.caption)
                            }
                            .padding()
                            .background(Color(.secondarySystemBackground))
                            .cornerRadius(10)
                        }

                        NavigationLink {
                            LegalDocumentView(title: "用户协议", fileName: "TermsOfUse")
                        } label: {
                            HStack {
                                Text("用户协议")
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundColor(.secondary)
                                    .font(.caption)
                            }
                            .padding()
                            .background(Color(.secondarySystemBackground))
                            .cornerRadius(10)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("说明")
        }
    }
}

struct LegalDocumentView: View {
    let title: String
    let fileName: String

    private var content: String {
        guard let url = Bundle.main.url(forResource: fileName, withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return "文档加载失败"
        }
        return text
    }

    var body: some View {
        ScrollView {
            Text(content)
                .font(.system(.body, design: .default))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct InfoBlock: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            Text(detail)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .cornerRadius(12)
    }
}

#Preview {
    ContentView()
        .environmentObject(CardStore())
}
