import SwiftUI
import UIKit

struct ExternalBridgeView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var customScheme = ""
    @State private var shortcutName = ""
    @State private var framesRefresh = 0
    @State private var status: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Внешние приложения и экран")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                Text("iOS запрещает фоновые тапы в чужих приложениях. Доступны честные пути: запуск по URL-схемам, быстрые команды и кадры от ReplayKit-трансляции пользователя.")
                    .font(.caption).foregroundStyle(Theme.muted(scheme))
                    .fixedSize(horizontal: false, vertical: true)

                Panel {
                    SectionTitle(title: "Приложения".uppercased())
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                        ForEach(ExternalAppBridge.presets) { app in
                            let available = ExternalAppBridge.canOpen(app.scheme)
                            Button {
                                _ = ExternalAppBridge.open(app.scheme)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: app.systemImage).foregroundStyle(Theme.accent)
                                    Text(app.name).font(.caption.weight(.semibold)).lineLimit(1)
                                    Spacer()
                                    Image(systemName: available ? "arrow.up.right.square" : "minus.circle")
                                        .font(.caption2)
                                        .foregroundStyle(available ? Theme.green : Theme.muted(scheme))
                                }
                                .padding(.horizontal, 10).frame(height: 38)
                                .background(Theme.surface2(scheme), in: RoundedRectangle(cornerRadius: 10))
                                .foregroundStyle(Theme.text(scheme))
                            }
                            .buttonStyle(.plain)
                            .disabled(!available)
                        }
                    }
                    HStack(spacing: 8) {
                        TextField("Своя схема, напр. spotify://", text: $customScheme)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .font(.caption.monospaced())
                        Button("Открыть") {
                            status = ExternalAppBridge.openCustomScheme(customScheme)
                                ? "Запрошено открытие: \(customScheme)"
                                : "Некорректная схема"
                        }
                        .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                        .disabled(customScheme.isEmpty)
                    }
                }

                Panel {
                    SectionTitle(title: "Apple Shortcuts".uppercased())
                    HStack(spacing: 8) {
                        TextField("Имя быстрой команды", text: $shortcutName)
                            .font(.caption)
                        Button("Запустить") {
                            status = ExternalAppBridge.runShortcut(name: shortcutName)
                                ? "Запущена быстрая команда: \(shortcutName)"
                                : "Не удалось открыть Shortcuts"
                        }
                        .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                        .disabled(shortcutName.isEmpty)
                    }
                }

                Panel {
                    SectionTitle(title: "Кадры экрана (ReplayKit)".uppercased())
                    framesContent
                    Button("Обновить кадры") { framesRefresh += 1 }
                        .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                }

                if let status {
                    Text(status).font(.caption).foregroundStyle(Theme.muted(scheme))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .nexusBackground()
        .navigationTitle("Внешние приложения")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var framesContent: some View {
        _ = framesRefresh
        if let frame = ScreenFrameReader.latestFrame() {
            if let image = frame.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            Text(frame.fileName + (frame.modifiedAt.map { " · \($0.formatted(date: .abbreviated, time: .shortened))" } ?? ""))
                .font(.caption2.monospaced()).foregroundStyle(Theme.muted(scheme))
            if let meta = frame.metaText, !meta.isEmpty {
                Text(meta).font(.caption2.monospaced()).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            Text("Кадров пока нет. Нужна трансляция экрана: отдельный ReplayKit Broadcast Upload Extension пишет кадры PNG/JPG и meta.json в общую папку Frames группы group.ai.iide.shared. Без расширения использовать этот раздел нельзя — и это ограничение iOS, а не баг.")
                .font(.caption).foregroundStyle(Theme.muted(scheme))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
