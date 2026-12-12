import Foundation
import Combine
import UIKit

@MainActor
final class SessionEngine: ObservableObject {
    enum Phase: String { case ready, reading, information, preparing, recording, paused, review, between, finished }
    @Published var index = 0
    @Published var phase: Phase = .ready
    @Published var remaining = 0
    @Published var error: String?
    @Published var lastAttempt: Attempt?
    @Published var busy = false
    let set: PracticeSet
    let questions: [Question]
    let examMode: Bool
    let audio = AudioService.shared
    private let store: StudyStore
    private var timer: Timer?
    private var deadline: Date?
    private var pausedPhase: Phase = .ready
    private var pausedTime: TimeInterval = 0
    private var activeFileName: String?
    private var generation = 0
    private var informationRead = false
    private var interruptionObserver: NSObjectProtocol?
    var question: Question { questions[index] }
    var isActive: Bool { [.reading, .information, .preparing, .recording, .paused, .between].contains(phase) || busy }
    var canRevealAnswer: Bool { !examMode && [.ready, .review].contains(phase) }

    init(set: PracticeSet, store: StudyStore, examMode: Bool, questions: [Question]? = nil) {
        self.set = set; self.store = store; self.examMode = examMode
        self.questions = questions ?? set.questions
        audio.onRecordingFailure = { [weak self] in
            self?.interrupt(); self?.error = "녹음에 문제가 생겼습니다. 저장된 답변을 확인하고 다시 시도해 주세요."
        }
        interruptionObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
            guard let value = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  value == AVAudioSession.InterruptionType.began.rawValue else { return }
            Task { @MainActor in self?.interrupt() }
        }
    }
    func start() async {
        guard phase == .ready, !busy else { return }
        busy = true; generation += 1
        let token = generation
        let granted = await audio.requestMicrophone()
        guard token == generation else { busy = false; return }
        busy = false
        guard granted else { error = "마이크 권한이 필요합니다. iPhone 설정 → SpeakPocket → 마이크를 켜 주세요."; return }
        UIApplication.shared.isIdleTimerDisabled = true
        if question.kind == .information && !informationRead {
            phase = .information
            beginTimer(seconds: 45)
        } else { readPrompt() }
    }
    private func readPrompt() {
        phase = .reading
        let token = generation
        let prompt = question.spokenPrompt
        // Q10 is heard twice in the real test; keep that rehearsal cue.
        let spoken = question.number == 10 ? prompt + " " + prompt : prompt
        audio.speak(spoken) { [weak self] in
            guard let self, self.generation == token, self.phase == .reading else { return }
            self.phase = .preparing
            self.beginTimer(seconds: self.question.preparationSeconds)
        }
    }
    private func beginTimer(seconds: Int) {
        timer?.invalidate(); remaining = seconds
        deadline = Date().addingTimeInterval(Double(seconds))
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }
    private func tick() {
        guard let deadline else { return }
        remaining = max(0, Int(ceil(deadline.timeIntervalSinceNow)))
        if phase == .recording { audio.updateMeter() }
        guard remaining == 0 else { return }
        timer?.invalidate(); timer = nil
        switch phase {
        case .information: informationRead = true; readPrompt()
        case .preparing: record()
        case .recording: finishRecording(interrupted: false)
        case .between: next(automaticallyStart: true)
        default: break
        }
    }
    func skipPreparation() {
        guard !examMode else { return }
        if phase == .information { timer?.invalidate(); informationRead = true; readPrompt() }
        else if phase == .preparing { timer?.invalidate(); record() }
    }
    private func record() {
        let name = UUID().uuidString + ".m4a"
        do {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            try audio.startRecording(at: store.recordingURL(name))
            activeFileName = name; phase = .recording
            beginTimer(seconds: question.responseSeconds)
        } catch {
            phase = .ready; activeFileName = nil; UIApplication.shared.isIdleTimerDisabled = false
            self.error = "녹음을 시작하지 못했습니다: \(error.localizedDescription)"
        }
    }
    func finishEarly() {
        guard !examMode, phase == .recording else { return }
        finishRecording(interrupted: false)
    }
    private func finishRecording(interrupted: Bool) {
        timer?.invalidate(); timer = nil
        let duration = audio.stopRecording()
        if let name = activeFileName {
            let url = store.recordingURL(name)
            if duration > 0.3 && FileManager.default.fileExists(atPath: url.path) {
                let attempt = Attempt(id: UUID(), setID: set.id, questionID: question.id, date: Date(), fileName: name, duration: duration, interrupted: interrupted, rating: nil)
                store.add(attempt); lastAttempt = attempt
            } else {
                try? FileManager.default.removeItem(at: url)
                error = "녹음이 너무 짧아 저장되지 않았습니다. 다시 연습해 주세요."
            }
        }
        activeFileName = nil
        if examMode && !interrupted && lastAttempt?.questionID == question.id {
            phase = .between; beginTimer(seconds: 2)
        } else {
            phase = lastAttempt?.questionID == question.id ? .review : .ready
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
    func pause() {
        guard !examMode, phase == .preparing || phase == .information || phase == .recording else { return }
        pausedPhase = phase; pausedTime = max(0, deadline?.timeIntervalSinceNow ?? 0)
        timer?.invalidate(); timer = nil
        if phase == .recording { audio.pauseRecording() }
        phase = .paused; UIApplication.shared.isIdleTimerDisabled = false
    }
    func resume() {
        guard phase == .paused else { return }
        if pausedPhase == .recording && !audio.resumeRecording() { interrupt(); return }
        phase = pausedPhase; beginTimer(seconds: max(1, Int(ceil(pausedTime))))
        UIApplication.shared.isIdleTimerDisabled = true
    }
    func retry() { audio.stopPlayback(); lastAttempt = nil; phase = .ready }
    func next(automaticallyStart: Bool = false) {
        audio.stopPlayback(); audio.stopSpeech(); timer?.invalidate()
        if index + 1 < questions.count {
            index += 1; lastAttempt = nil; phase = .ready
            if automaticallyStart { Task { await start() } }
        } else { phase = .finished; UIApplication.shared.isIdleTimerDisabled = false }
    }
    func interrupt() {
        generation += 1; busy = false
        timer?.invalidate(); timer = nil; audio.stopSpeech()
        if phase == .recording || (phase == .paused && pausedPhase == .recording) {
            finishRecording(interrupted: true)
            error = "연습이 중단되었습니다. 녹음한 부분은 기록에 저장했습니다."
        } else if isActive { phase = .ready }
        audio.stopPlayback(); UIApplication.shared.isIdleTimerDisabled = false
    }
    func cleanup() {
        interrupt(); audio.deactivate()
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver); self.interruptionObserver = nil }
    }
}

import AVFoundation
