import Foundation
import Combine

enum FitnessBodyArea: String, CaseIterable, Codable, Identifiable {
    case fullBody = "全身", shoulders = "肩颈", chest = "胸部", back = "背部"
    case core = "核心", arms = "手臂", hips = "臀部", legs = "腿部"

    var id: Self { self }
}

enum FitnessReaction: String, Codable {
    case none, like, dislike
}

struct FitnessVideo: Identifiable, Codable, Equatable {
    let id: String
    var title: String
    var areas: Set<FitnessBodyArea>
    let addedAt: Date
    var reaction: FitnessReaction = .none
    var poster: URL?
}

struct FitnessTraining: Codable, Identifiable {
    let id: String
    let title: String
}

@MainActor final class FitnessLibrary: ObservableObject {
    private struct Archive: Codable {
        var videos: [FitnessVideo] = []
        var training: [String: [FitnessTraining]] = [:]
    }

    private let file: URL
    private var writable = true
    @Published private var archive = Archive()
    @Published private(set) var error: String?

    init(root: URL) {
        file = root.appendingPathComponent("collection.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            archive = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: file))
        } catch {
            writable = false
            self.error = L("无法读取健身收藏，原文件已保留。")
        }
    }

    var videos: [FitnessVideo] {
        archive.videos.sorted {
            $0.addedAt == $1.addedAt ? $0.id > $1.id : $0.addedAt > $1.addedAt
        }
    }

    var recommendations: [FitnessVideo] {
        let ordered = videos
        return ordered.filter { $0.reaction == .like } + ordered.filter { $0.reaction != .like }
    }

    func video(_ id: String) -> FitnessVideo? { archive.videos.first { $0.id == id } }

    func add(_ id: String, title: String, areas: Set<FitnessBodyArea>, now: Date = .now) -> Bool {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard video(id) == nil, !title.isEmpty, !areas.isEmpty else { return false }
        return change { $0.videos.append(FitnessVideo(id: id, title: title, areas: areas, addedAt: now)) }
    }

    func edit(_ id: String, title: String, areas: Set<FitnessBodyArea>) -> Bool {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !areas.isEmpty, let index = position(id) else { return false }
        return change {
            $0.videos[index].title = title
            $0.videos[index].areas = areas
        }
    }

    func rememberPoster(_ url: URL, for id: String) {
        guard Self.permitsPoster(url), let index = position(id), archive.videos[index].poster != url else { return }
        _ = change { $0.videos[index].poster = url }
    }

    nonisolated static func permitsPoster(_ url: URL) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil, url.port == nil,
              let host = url.host?.lowercased() else { return false }
        return ["douyinpic.com", "byteimg.com", "douyincdn.com"].contains { host == $0 || host.hasSuffix(".\($0)") }
    }

    func remove(_ id: String) {
        guard let index = position(id) else { return }
        _ = change { $0.videos.remove(at: index) }
    }

    @discardableResult func toggleReaction(_ reaction: FitnessReaction, for id: String) -> Bool {
        guard let index = position(id) else { return false }
        return change { $0.videos[index].reaction = $0.videos[index].reaction == reaction ? .none : reaction }
    }

    func training(on date: Date) -> [FitnessTraining] { archive.training[dayKey(date)] ?? [] }

    func trainingDayCount(for id: String) -> Int {
        archive.training.values.count { records in records.contains { $0.id == id } }
    }

    func toggleTraining(_ id: String, on date: Date) {
        guard let video = video(id) else { return }
        let key = dayKey(date)
        var records = archive.training[key] ?? []
        if let index = records.firstIndex(where: { $0.id == id }) {
            records.remove(at: index)
        } else {
            records.append(FitnessTraining(id: id, title: video.title))
        }
        _ = change { $0.training[key] = records.isEmpty ? nil : records }
    }

    private func position(_ id: String) -> Int? { archive.videos.firstIndex { $0.id == id } }

    private func dayKey(_ date: Date) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year!)-\(parts.month!)-\(parts.day!)"
    }

    private func change(_ update: (inout Archive) -> Void) -> Bool {
        guard writable else { return false }
        var next = archive
        update(&next)
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(next).write(to: file, options: .atomic)
            archive = next
            error = nil
            return true
        } catch {
            self.error = L("无法保存健身收藏，请检查本机存储权限。")
            return false
        }
    }
}
