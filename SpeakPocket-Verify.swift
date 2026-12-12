import Foundation

@main
struct Verify {
    @MainActor static func main() throws {
        let args = CommandLine.arguments
        let content = URL(fileURLWithPath: args[1])
        let temp = URL(fileURLWithPath: args[2], isDirectory: true).appendingPathComponent(UUID().uuidString)
        let store = StudyStore(directory: temp, contentURL: content)
        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            if !condition() { fatalError("FAIL: " + message) }
            print("PASS: " + message)
        }
        check(store.sets.count == 10, "10 sets decode with Swift Codable")
        let questions = store.sets.flatMap(\.questions)
        check(questions.count == 110, "110 questions")
        check(Set(questions.map(\.id)).count == 110, "Every question ID is unique")
        let expectedKinds: [QuestionKind] = [.read, .read, .picture, .picture, .interview, .interview, .interview, .information, .information, .information, .opinion]
        let expectedPreparation = [45,45,45,45,3,3,3,3,3,3,45]
        let expectedResponse = [45,45,30,30,15,15,30,15,15,30,60]
        for set in store.sets {
            check(set.questions.map(\.kind) == expectedKinds && set.questions.map(\.number) == Array(1...11), "Set \(set.id): question ordering")
            check(set.questions.map(\.preparationSeconds) == expectedPreparation && set.questions.map(\.responseSeconds) == expectedResponse, "Set \(set.id): preparation and response times")
            check(set.questions.allSatisfy { !$0.prompt.isEmpty && !$0.translation.isEmpty && !$0.modelAnswer.isEmpty && !$0.coaching.isEmpty }, "Set \(set.id): answers and Korean guidance complete")
            let info = set.questions.filter { $0.kind == .information }
            check(info.count == 3 && info.allSatisfy { $0.schedule?.rows.count == 5 }, "Set \(set.id): full information tables")
        }
        check(questions.compactMap(\.photoIndex).sorted() == Array(0..<20), "20 distinct scene references")
        let id = questions[0].id
        store.toggleBookmark(id)
        store.data.notes[id] = "Try again with clearer stress."
        store.data.dailyGoal = 7
        store.save()
        let fileName = "test-answer.m4a"
        try Data([1,2,3]).write(to: store.recordingURL(fileName))
        let attempt = Attempt(id: UUID(), setID: 1, questionID: id, date: Date(), fileName: fileName, duration: 12.5, interrupted: false, rating: nil)
        store.add(attempt)
        store.rate(attempt.id, rating: 4)
        let reopened = StudyStore(directory: temp, contentURL: content)
        check(reopened.data.bookmarks.contains(id), "Bookmark persists across reopening")
        check(reopened.data.notes[id] == "Try again with clearer stress.", "Note persists across reopening")
        check(reopened.data.dailyGoal == 7, "Daily target persists")
        check(reopened.data.attempts.first?.rating == 4, "Recording metadata and self-rating persist")
        check(reopened.completedQuestions(in: 1) == 1 && reopened.todayCount == 1 && reopened.streak == 1, "Progress, daily count, and streak")
        reopened.add(Attempt(id: UUID(), setID: 1, questionID: questions[1].id, date: Date(), fileName: "interrupted.m4a", duration: 5, interrupted: true, rating: nil))
        check(reopened.completedQuestions(in: 1) == 1 && reopened.todayCount == 1, "Interrupted answers do not count as completed")
        reopened.add(Attempt(id: UUID(), setID: 1, questionID: id, date: Date(), fileName: "retry.m4a", duration: 8, interrupted: false, rating: nil))
        check(reopened.completedQuestions(in: 1) == 1, "Repeated answers do not double-count set completion")
        reopened.toggleBookmark(id)
        check(!reopened.data.bookmarks.contains(id), "Bookmark toggle removes saved question")
        reopened.delete(attempt)
        check(!FileManager.default.fileExists(atPath: reopened.recordingURL(fileName).path), "Deleting an attempt removes its audio file")
        check(!reopened.data.attempts.contains { $0.id == attempt.id }, "Deleting an attempt removes its record")
        // Broken data is preserved before fresh data is saved.
        let bad = temp.appendingPathComponent("study.json")
        let original = Data("broken-json".utf8)
        try original.write(to: bad)
        let recovered = StudyStore(directory: temp, contentURL: content)
        check(recovered.errorMessage != nil, "Unreadable saved data produces a visible notice")
        let backups = try FileManager.default.contentsOfDirectory(at: temp, includingPropertiesForKeys: nil).filter { $0.lastPathComponent.hasPrefix("study-recovery-") }
        check(backups.count == 1, "Unreadable state is backed up")
        let recoveredBytes = try Data(contentsOf: backups[0])
        check(recoveredBytes == original, "Recovery copy preserves original bytes")
        recovered.save()
        check(StudyStore(directory: temp, contentURL: content).data.attempts.isEmpty, "Fresh state can be reopened after recovery")
        print("All data and persistence checks passed.")
    }
}
