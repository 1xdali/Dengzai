import SwiftUI
struct ClockWeatherSettings: View {
    @ObservedObject var store: WeatherStore
    @State private var choosing = false
    var body: some View { SettingsRow(title: "天气城市", detail: store.city.map { $0.name + ($0.region.isEmpty ? "" : " · " + $0.region) } ?? "选择城市后显示当前天气") { HStack(spacing: 8) {
                if store.city != nil { Button(L("清除")) { store.select(nil) }.buttonStyle(SettingsActionStyle()) }
                Button(store.city == nil ? L("选择…") : L("更换…")) { choosing = true }.buttonStyle(SettingsActionStyle()).disabled(!store.networkAllowed) }
        }.sheet(isPresented: $choosing) { WeatherCityPicker(store: store) } } }

struct ClockWeatherBentoDetail: View {
    @ObservedObject var store: WeatherStore
    @State private var choosing = false

    private var cityLabel: String {
        store.city.map { $0.name + ($0.region.isEmpty ? "" : " · " + $0.region) } ?? L("选择城市后显示当前天气")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("天气城市"))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(SettingsMetrics.muted)
                Text(cityLabel)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(store.city == nil ? SettingsMetrics.muted : SettingsMetrics.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            HStack(spacing: 6) {
                if store.networkAllowed {
                    Button(store.city == nil ? L("选择…") : L("更换…")) { choosing = true }
                        .buttonStyle(SettingsActionStyle(horizontalPadding: 11))
                } else {
                    Button(L("恢复天气联网")) { store.networkAllowed = true }.buttonStyle(SettingsActionStyle())
                }
                if store.city != nil {
                    Button(L("清除")) { store.select(nil) }
                        .buttonStyle(SettingsActionStyle(horizontalPadding: 10))
                }
                Spacer(minLength: 0)
            }
        }
        .sheet(isPresented: $choosing) { WeatherCityPicker(store: store) }
    }
}
private struct WeatherCityPicker: View {
    @ObservedObject var store: WeatherStore
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var query = ""
    @State private var search: Search?
    @State private var results: [WeatherCity] = []
    @State private var busy = false
    @State private var message: String?
    private struct Search: Equatable { let id = UUID(); let query: String }
    private var name: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View { VStack(alignment: .leading, spacing: 12) { HStack { VStack(alignment: .leading, spacing: 3) { Text(L("选择天气城市")).font(.system(size: 17, weight: .semibold))
                    Text(L("按城市名称查询，无需定位权限。")).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted) }
                Spacer()
                Button(L("取消")) { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(SettingsActionStyle()) }
            HStack { TextField(L("例如上海或 Shanghai"), text: $query).focused($focused).onSubmit(lookup)
                Button(L("搜索"), action: lookup).buttonStyle(SettingsActionStyle(role: .prominent)).disabled(name.count < 2 || name.count > 80 || !store.networkAllowed) }
            if busy { HStack(spacing: 6) { ProgressView().controlSize(.small); Text(L("正在查找城市…")) }.font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted) }
            if let message { Text(message).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted) }
            ScrollView { LazyVStack(spacing: 1) { ForEach(results) { city in
                        Button { guard store.networkAllowed else { return }
                            store.select(city)
                            dismiss()
                        } label: { HStack(spacing: 8) { Image(systemName: "location.circle").foregroundStyle(Color.blue)
                                Text(city.name).lineLimit(1)
                                Spacer()
                                Text(city.region).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).lineLimit(1)
                            }.padding(.horizontal, 8).frame(height: 31).contentShape(Rectangle())
                        }.buttonStyle(.plain) } }
            }.background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: 8))
            HStack(spacing: 6) { Text(L("数据来源")).foregroundStyle(SettingsMetrics.muted)
                Link("Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
                Link("GeoNames", destination: URL(string: "https://www.geonames.org/")!)
            }.font(SettingsMetrics.caption)
        }.padding(18).frame(width: 395, height: 303).font(SettingsMetrics.body).foregroundStyle(SettingsMetrics.ink).background(SettingsMetrics.page)
            .onAppear { focused = true }.onChange(of: name) { _ in search = nil; results = []; message = nil; busy = false }
            .onChange(of: store.networkAllowed) { if !$0 { dismiss() } }.task(id: search) { if let search { await load(search) } } }
    private func lookup() { guard store.networkAllowed, (2...80).contains(name.count) else { return }
        search = Search(query: name) }
    @MainActor private func load(_ request: Search) async { busy = true; results = []; message = nil
        do { let cities = try await store.search(request.query)
            guard !Task.isCancelled, search == request else { return }
            results = cities
            if cities.isEmpty { message = L("没找到城市，试试其他拼写。") }
        } catch { guard !Task.isCancelled, search == request else { return }
            message = L("暂时无法查找，请稍后重试。") }
        busy = false } }
