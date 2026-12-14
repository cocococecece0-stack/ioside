import SwiftUI

struct ModelsView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var search = ""
    @State private var loading = false

    private var filtered: [ModelDescriptor] {
        let all = state.provider.models
        guard !search.isEmpty else { return all }
        return all.filter { model in
            let inName = model.name.localizedCaseInsensitiveContains(search)
            let inID = model.id.localizedCaseInsensitiveContains(search)
            return inName || inID
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                searchBar
                catalogContent
                routerLink
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .nexusBackground()
        .navigationTitle(L10n.models)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var header: some View {
        HStack {
            Text("Модели").font(.system(size: 28, weight: .bold, design: .rounded))
            Spacer()
            Button { Task { await discover() } } label: {
                Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(Theme.accent)
            }
            .disabled(loading)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted(scheme))
            TextField("Поиск моделей", text: $search)
        }
        .padding(.horizontal, 12).frame(height: 44)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border(scheme), lineWidth: 1))
    }

    @ViewBuilder
    private var catalogContent: some View {
        if state.provider.models.isEmpty {
            Panel {
                Text("Каталог пуст. Откройте раздел «Провайдеры», сохраните ключ и нажмите «Обнаружить модели».")
                    .font(.subheadline).foregroundStyle(Theme.muted(scheme))
                PrimaryButton(title: "Обнаружить модели", icon: "sparkles", busy: loading) { Task { await discover() } }
            }
        } else {
            ForEach(filtered) { model in
                ModelRow(model: model, selected: model.key == state.provider.selectedModel?.key) {
                    state.provider.selectedProviderID = model.providerID
                    state.provider.selectedModelID = model.id
                }
            }
        }
    }

    private var routerLink: some View {
        NavigationLink { RouterView() } label: {
            Panel {
                HStack {
                    Image(systemName: "arrow.triangle.branch").foregroundStyle(Theme.accent)
                    Text("Профили маршрутизации").font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                }
            }
        }
    }

    private func discover() async {
        loading = true
        defer { loading = false }
        do { _ = try await state.provider.discoverModels() }
        catch { state.provider.errorMessage = error.localizedDescription }
    }
}

private struct ModelRow: View {
    @Environment(\.colorScheme) private var scheme
    let model: ModelDescriptor
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(model.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text(scheme))
                    Spacer()
                    if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green) }
                }
                Text("\(model.providerID) / \(model.id)")
                    .font(.caption2).foregroundStyle(Theme.muted(scheme)).lineLimit(1).truncationMode(.middle)
                HStack(spacing: 8) {
                    if let ctx = model.context { badge("\(ctx / 1000)k") }
                    if model.supportsTools { badge("инструменты") }
                    if model.supportsVision { badge("изображения") }
                    if model.supportsReasoning { badge("reasoning") }
                    if model.supportsStreaming { badge("поток") }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(13)
            .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(
                selected ? Theme.accent : Theme.border(scheme), lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
    }

    private func badge(_ text: String) -> some View {
        Text(text).font(.system(size: 9, weight: .semibold))
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Theme.accent.opacity(0.13), in: Capsule())
            .foregroundStyle(Theme.accent)
    }
}

struct RouterView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Маршрутизация").font(.system(size: 26, weight: .bold, design: .rounded))
                Text("Назначьте модель для каждой операции. Агент и чат будут использовать выбранный профиль.")
                    .font(.subheadline).foregroundStyle(Theme.muted(scheme))
                ForEach(state.provider.profiles.indices, id: \.self) { index in
                    Panel {
                        TextField("Название профиля", text: Binding(
                            get: { state.provider.profiles[index].name },
                            set: { state.provider.profiles[index].name = $0; state.provider.saveProfiles() }))
                        .font(.subheadline.weight(.semibold))
                        routeRow("Основная", key: Binding(get: { state.provider.profiles[index].primary },
                                                          set: { state.provider.profiles[index].primary = $0; state.provider.saveProfiles() }))
                        routeRow("Резервная", key: Binding(get: { state.provider.profiles[index].fallback },
                                                          set: { state.provider.profiles[index].fallback = $0; state.provider.saveProfiles() }))
                        routeRow("Сложные задачи", key: Binding(get: { state.provider.profiles[index].complex },
                                                               set: { state.provider.profiles[index].complex = $0; state.provider.saveProfiles() }))
                        routeRow("Быстрый ответ", key: Binding(get: { state.provider.profiles[index].fast },
                                                              set: { state.provider.profiles[index].fast = $0; state.provider.saveProfiles() }))
                        routeRow("Код", key: Binding(get: { state.provider.profiles[index].code },
                                                    set: { state.provider.profiles[index].code = $0; state.provider.saveProfiles() }))
                        routeRow("Анализ", key: Binding(get: { state.provider.profiles[index].analysis },
                                                       set: { state.provider.profiles[index].analysis = $0; state.provider.saveProfiles() }))
                    }
                }
            }
            .padding(16)
        }
        .nexusBackground()
        .navigationTitle("Маршрутизация")
    }

    private func routeRow(_ title: String, key: Binding<String>) -> some View {
        HStack {
            Text(title).font(.caption).foregroundStyle(Theme.muted(scheme))
            Spacer()
            Picker("", selection: key) {
                Text("—").tag("")
                ForEach(state.provider.models) { model in Text(model.name).tag(model.key) }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: 180)
        }
    }
}

struct ProvidersView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var selectedID = "openai"
    @State private var baseURL = ""
    @State private var key = ""
    @State private var headerName = ""
    @State private var headerValue = ""
    @State private var message = ""
    @State private var loading = false

    private var preset: ProviderPreset {
        if let found = ProviderPresets.all.first(where: { $0.id == selectedID }) {
            return found
        }
        if let imported = state.provider.importedProviders.first(where: { $0.id == selectedID }) {
            return ProviderPreset(id: imported.id, name: imported.name, baseURL: imported.baseURL,
                                  note: "Импортирован из OpenCode · \(imported.kind.title)")
        }
        return ProviderPresets.all[0]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(ProviderPresets.all) { item in
                            Button {
                                selectedID = item.id
                                baseURL = state.provider.defaultBaseURL(for: item.id)
                                key = ""
                            } label: {
                                VStack(spacing: 4) {
                                    Text(item.name).font(.caption.weight(.semibold))
                                    StatusDot(active: state.provider.keyPresent[item.id] == true)
                                }
                                .padding(.horizontal, 12).padding(.vertical, 9)
                                .background(selectedID == item.id ? Theme.accent.opacity(0.2) : Theme.surface(scheme),
                                            in: RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(
                                    selectedID == item.id ? Theme.accent : Theme.border(scheme)))
                                .foregroundStyle(Theme.text(scheme))
                            }
                            .buttonStyle(.plain)
                        }
                        ForEach(state.provider.importedProviders) { item in
                            Button {
                                selectedID = item.id
                                baseURL = item.baseURL
                                key = ""
                            } label: {
                                VStack(spacing: 4) {
                                    Text(item.name).font(.caption.weight(.semibold))
                                    StatusDot(active: state.provider.keyPresent[item.id] == true)
                                }
                                .padding(.horizontal, 12).padding(.vertical, 9)
                                .background(selectedID == item.id ? Theme.accent.opacity(0.2) : Theme.surface(scheme),
                                            in: RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(
                                    selectedID == item.id ? Theme.accent : Theme.border(scheme)))
                                .foregroundStyle(Theme.text(scheme))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.hidden)

                NavigationLink { OpenCodeImportView() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "square.and.arrow.down").foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Импорт из OpenCode").font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.text(scheme))
                            Text("JSON/JSONC-конфиг: провайдеры, роутеры, модели, ключи в Keychain")
                                .font(.caption).foregroundStyle(Theme.muted(scheme))
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.muted(scheme))
                    }
                    .padding(13)
                    .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.border(scheme), lineWidth: 1))
                }

                Panel {
                    SectionTitle(title: preset.name.uppercased())
                    Text(preset.note).font(.caption).foregroundStyle(Theme.muted(scheme))
                    labeledField(L10n.baseURL, text: $baseURL)
                    labeledField(L10n.apiKey, text: $key, secure: true)
                    HStack {
                        labeledField("Заголовок", text: $headerName)
                        labeledField("Значение", text: $headerValue)
                    }
                    Button("Добавить заголовок") {
                        if !headerName.isEmpty {
                            state.provider.setHeader(name: headerName, value: headerValue, providerID: selectedID)
                            headerName = ""; headerValue = ""
                        }
                    }
                    .font(.caption).foregroundStyle(Theme.accent)

                    if !state.provider.headers(for: selectedID).isEmpty {
                        Text("Заголовки: \(state.provider.headers(for: selectedID).keys.joined(separator: ", "))")
                            .font(.caption2).foregroundStyle(Theme.muted(scheme))
                    }

                    PrimaryButton(title: L10n.saveConnection, icon: "lock.fill") {
                        do {
                            state.provider.setBaseURL(baseURL, providerID: selectedID)
                            if !key.isEmpty { try state.provider.saveKey(key, providerID: selectedID); key = "" }
                            state.provider.selectedProviderID = selectedID
                            message = "Подключение сохранено в Keychain."
                        } catch { message = error.localizedDescription }
                    }
                    HStack {
                        PrimaryButton(title: "Обнаружить модели", icon: "sparkles", busy: loading) {
                            Task {
                                loading = true
                                state.provider.selectedProviderID = selectedID
                                do {
                                    state.provider.setBaseURL(baseURL, providerID: selectedID)
                                    if !key.isEmpty { try state.provider.saveKey(key, providerID: selectedID); key = "" }
                                    let found = try await state.provider.discoverModels(providerID: selectedID)
                                    message = "Найдено моделей: \(found.count)"
                                } catch { message = error.localizedDescription }
                                loading = false
                            }
                        }
                        if state.provider.keyPresent[selectedID] == true {
                            Button("Удалить ключ") {
                                try? state.provider.deleteKey(providerID: selectedID)
                                message = "Ключ удалён."
                            }
                            .font(.caption).foregroundStyle(Theme.red)
                        }
                    }
                    if !message.isEmpty { Text(message).font(.caption).foregroundStyle(Theme.muted(scheme)) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 48)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 8) }
        .nexusBackground()
        .navigationTitle(L10n.providers)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            selectedID = state.provider.selectedProviderID
            baseURL = state.provider.defaultBaseURL(for: selectedID)
        }
    }

    private func labeledField(_ label: String, text: Binding<String>, secure: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased()).font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.muted(scheme))
            Group {
                if secure { SecureField("••••••••", text: text) }
                else { TextField("", text: text) }
            }
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .padding(.horizontal, 11).frame(height: 42)
            .background(Theme.surface2(scheme), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

extension ProviderStore {
    func defaultBaseURL(for id: String) -> String {
        UserDefaults.standard.string(forKey: "nexus.baseURL.\(id)")
            ?? ProviderPresets.all.first { $0.id == id }?.baseURL ?? ""
    }
}
