import AVFoundation
import Observation

@MainActor @Observable final class ChatVoiceInput {
    enum Phase {
        case idle, requesting, recording, ready
    }

    private(set) var phase = Phase.idle
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var recordingURL: URL?
    @ObservationIgnored private var operation: Task<Void, Never>?
    @ObservationIgnored private var limit: Task<Void, Never>?

    func start(using api: GuiWeiAPI, maxSeconds: Int) {
        guard phase == .idle else { return }
        phase = .requesting
        operation = Task {
            let allowed = await AVAudioApplication.requestRecordPermission()
            guard !Task.isCancelled else { return }
            operation = nil
            guard allowed else {
                phase = .idle
                api.alert = "请在 iPhone 设置中允许归位访问麦克风"
                return
            }
            do {
                try startRecording(maxSeconds: maxSeconds)
                limit = Task {
                    try? await Task.sleep(for: .seconds(maxSeconds))
                    guard !Task.isCancelled else { return }
                    stopCapture()
                    phase = .ready
                }
            } catch {
                cancel()
                api.alert = "无法开始录音，请检查麦克风后重试"
            }
        }
    }

    func finish(using api: GuiWeiAPI, submit: (Data) -> Void) {
        if phase == .requesting { cancel() }
        guard let url = recordingURL else { return }
        stopCapture()
        recordingURL = nil
        phase = .idle
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let audio = try Data(contentsOf: url)
            submit(audio)
        } catch {
            api.report(error)
        }
    }

    func cancel() {
        operation?.cancel()
        operation = nil
        stopCapture()
        if let recordingURL { try? FileManager.default.removeItem(at: recordingURL) }
        recordingURL = nil
        phase = .idle
    }

    private func startRecording(maxSeconds: Int) throws {
        let session = AVAudioSession.sharedInstance()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathExtension("m4a")
        recordingURL = url
        try session.setCategory(.record, mode: .measurement)
        let audioRecorder = try AVAudioRecorder(url: url, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 32_000,
        ])
        try session.setActive(true)
        recorder = audioRecorder
        guard audioRecorder.record(forDuration: TimeInterval(maxSeconds)) else {
            throw APIError(message: "无法录音")
        }
        phase = .recording
    }

    private func stopCapture() {
        limit?.cancel()
        limit = nil
        guard let recorder else { return }
        recorder.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        self.recorder = nil
    }
}
