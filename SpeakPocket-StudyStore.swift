import Foundation
import Combine

@MainActor
final class StudyStore: ObservableObject {
    @Published var data = StudyData()
    @Published var errorMessage: String?
    @Published var loadError: String?
    let sets: [PracticeSet]
    let directory: URL
    private let stateURL: URL
    private var storageAvailable = true

    init(directory: URL? = nil, contentURL: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("SpeakPocket", isDirectory: true)
        stateURL = self.directory.appendingPathComponent("study.json")
        do {
            guard let url = contentURL ?? Bundle.main.url(forResource: "practice-sets", withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile)
            }
            sets = try JSONDecoder().decode([PracticeSet].self, from: Data(contentsOf: url))
        } catch {
            sets = []
            loadError = "연습 문제를 불러오지 못했습니다. 앱을 다시 설치해 주세요."
        }
        do {
            try FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: stateURL.path) {
                data = try JSONDecoder().decode(StudyData.self, from: Data(contentsOf: stateURL))
            }
        } catch {
            if FileManager.default.fileExists(atPath: stateURL.path) {
                let backup = self.directory.appendingPathComponent("study-recovery-" + UUID().uuidString + ".json")
                do {
                    try FileManager.default.copyItem(at: stateURL, to: backup)
                    errorMessage = "기존 기록을 읽지 못해 복구용 사본을 보관했습니다. 새 기록으로 시작합니다."
                } catch {
                    storageAvailable = false
                    errorMessage = "기록을 복구하지 못했습니다. 저장 공간과 접근 권한을 확인해 주세요."
                }
            } else {
                storageAvailable = false
                errorMessage = "학습 기록 폴더를 만들지 못했습니다: \(error.localizedDescription)"
            }
        }
    }
    func save() {
        guard storageAvailable else { errorMessage = "기록 저장 공간에 접근할 수 없습니다. 앱을 다시 실행해 주세요."; return }
        do {
            let bytes = try JSONEncoder().encode(data)
            try bytes.write(to: stateURL, options: .atomic)
        } catch { errorMessage = "기록을 저장하지 못했습니다: \(error.localizedDescription)" }
    }
    func add(_ attempt: Attempt) { data.attempts.insert(attempt, at: 0); save() }
    func recordingURL(_ name: String) -> URL { directory.appendingPathComponent(name) }
    func question(_ id: String) -> Question? { sets.lazy.flatMap(\.questions).first { $0.id == id } }
    func set(for questionID: String) -> PracticeSet? { sets.first { $0.questions.contains { $0.id == questionID } } }
    func completedQuestions(in id: Int) -> Int {
        Set(data.attempts.filter { $0.setID == id && !$0.interrupted }.map(\.questionID)).count
    }
    var todayCount: Int { data.attempts.filter { Calendar.current.isDateInToday($0.date) && !$0.interrupted }.count }
    var studyDays: Int { Set(data.attempts.map { Calendar.current.startOfDay(for: $0.date) }).count }
    var streak: Int {
        let days = Set(data.attempts.map { Calendar.current.startOfDay(for: $0.date) })
        var day = Calendar.current.startOfDay(for: Date())
        if !days.contains(day) { day = Calendar.current.date(byAdding: .day, value: -1, to: day)! }
        var count = 0
        while days.contains(day) { count += 1; day = Calendar.current.date(byAdding: .day, value: -1, to: day)! }
        return count
    }
    func toggleBookmark(_ id: String) {
        if data.bookmarks.contains(id) { data.bookmarks.remove(id) } else { data.bookmarks.insert(id) }
        save()
    }
    func rate(_ id: UUID, rating: Int) {
        guard let index = data.attempts.firstIndex(where: { $0.id == id }) else { return }
        data.attempts[index].rating = rating; save()
    }
    func delete(_ attempt: Attempt) {
        do {
            let url = recordingURL(attempt.fileName)
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            data.attempts.removeAll { $0.id == attempt.id }; save()
        } catch { errorMessage = "녹음을 삭제하지 못했습니다: \(error.localizedDescription)" }
    }
}
