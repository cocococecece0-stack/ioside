import SwiftUI
import UniformTypeIdentifiers

struct OpenCodeImportView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var jsonText = ""
    @State private var message = ""
    @State private var pickingFile = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Импорт из OpenCode").font(.system(size: 26, weight: .bold, design: .rounded))
                Text("Вставьте JSON/JSONC-конфиг OpenCode или выберите файл .json. Ключи попадут только в Keychain, конфигурации и модели сохранятся на устройстве.")
                    .font(.subheadline).foregroundStyle(Theme.muted(scheme))
                    .fixedSize(horizontal: false, vertical: true)

                Panel {
                    SectionTitle(title: "Конфиг провайдеров".uppercased())
                    TextEditor(text: $jsonText)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(height: 170)
                        .scrollContentBackground(.hidden)
                        .background(Theme.surface2(scheme), in: RoundedRectangle(cornerRadius: 10))
                        .accessibilityLabel("Текст конфига OpenCode")
                    HStack(spacing: 10) {
                        PrimaryButton(title: "Импортировать", icon: "square.and.arrow.down", busy: false) { importText() }
                        Button { pickingFile = true } label: {
                            Label("Файл", systemImage: "doc").font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .tint(Theme.accent)
                    }
                    if !message.isEmpty {
                        Text(message).font(.caption).foregroundStyle(Theme.muted(scheme))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if !state.provider.importedProviders.isEmpty {
                    Panel {
                        SectionTitle(title: "Импортированные провайдеры".uppercased())
                        ForEach(state.provider.importedProviders) { provider in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(provider.name).font(.subheadline.weight(.semibold))
                                    Text("\(provider.kind.title) · \(provider.models.count) моделей")
                                        .font(.caption2).foregroundStyle(Theme.muted(scheme))
                                    Text(provider.baseURL)
                                        .font(.caption2.monospaced()).foregroundStyle(Theme.muted(scheme)).lineLimit(1)
                                }
                                Spacer()
                                StatusDot(active: state.provider.keyPresent[provider.id] == true)
                                if state.provider.selectedProviderID == provider.id {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { select(provider) }
                            Button(role: .destructive) {
                                state.provider.deleteImported(providerID: provider.id)
                            } label: { Image(systemName: "trash").font(.caption) }
                            .buttonStyle(.plain)
                            Divider().background(Theme.border(scheme))
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 48)
        }
        .scrollIndicators(.hidden)
        .nexusBackground()
        .navigationTitle("Импорт провайдеров")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.json, .text]) { result in
            switch result {
            case .success(let url):
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do {
                    jsonText = try String(contentsOf: url, encoding: .utf8)
                    importText()
                } catch {
                    message = "Не удалось прочитать файл: \(error.localizedDescription)"
                }
            case .failure(let error):
                if (error as NSError).code != CocoaError.userCancelled.rawValue {
                    message = "Ошибка выбора файла: \(error.localizedDescription)"
                }
            }
        }
    }

    private func importText() {
        do {
            let result = try OpenCodeImporter.importFromJSONText(jsonText)
            let count = state.provider.applyImported(result)
            let keys = result.keysByProviderID.count
            message = "Импортировано провайдеров: \(count), ключей в Keychain: \(keys). Плейсхолдеры вида {env:...} ключами не считаются — вставьте такие ключи вручную в «Провайдеры»."
            jsonText = ""
        } catch {
            message = "Ошибка импорта: \(error.localizedDescription)"
        }
    }

    private func select(_ provider: AIProviderConfig) {
        state.provider.selectedProviderID = provider.id
        if let model = provider.selectedModelID ?? provider.models.first?.id {
            state.provider.selectedModelID = model
        }
        message = "Активный провайдер: \(provider.name)"
    }
}
