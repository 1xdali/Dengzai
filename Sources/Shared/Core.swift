import Foundation

enum Notebook {
    static let dataSource = "4080e43c-7bb0-8090-886b-000be261c45e"
    static let databaseURL = "https://www.notion.so/4080e43c7bb080589571e6031802abdd"
}

struct NoteError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
