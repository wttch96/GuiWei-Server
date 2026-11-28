import AVFoundation
import Observation

@MainActor @Observable final class ChatVoiceInput {
    enum Phase {
        case idle, requesting, recording, sending
    }

    private(set) var phase = Phase.idle
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var recordingURL: URL?
    @ObservationIgnored private var operation: Task<Void, Never>?
    @ObservationIgnored private var limit: Task<Void, Never>?

    func start(using api: GuiWeiAPI, maxSeconds: Int, submit: @escaping (Data) async throws -> Void) {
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
                try startRecording()
                limit = Task {
                    try? await Task.sleep(for: .seconds(maxSeconds))
                    guard !Task.isCancelled else { return }
                    finish(using: api, submit: submit)
                }
            } catch {
                cancel()
                api.alert = "无法开始录音，请检查麦克风后重试"
            }
        }
    }

    func finish(using api: GuiWeiAPI, submit: @escaping (Data) async throws -> Void) {
        guard phase == .recording, let url = recordingURL else { return }
        stopRecording()
        phase = .sending
        Task {
            defer {
                try? FileManager.default.removeItem(at: url)
                phase = .idle
            }
            do {
                let audio = try Data(contentsOf: url)
                try await submit(audio)
            } catch {
                api.report(error)
            }
        }
    }

    func cancel() {
        guard phase == .requesting || phase == .recording else { return }
        operation?.cancel()
        operation = nil
        let url = recordingURL
        stopRecording()
        if let url { try? FileManager.default.removeItem(at: url) }
        phase = .idle
    }

    private func startRecording() throws {
        let session = AVAudioSession.sharedInstance()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathExtension("m4a")
        recordingURL = url
        try session.setCategory(.record, mode: .measurement)
        try session.setActive(true)
        let audioRecorder = try AVAudioRecorder(url: url, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 32_000,
        ])
        guard audioRecorder.record() else { throw APIError(message: "无法录音") }
        recorder = audioRecorder
        phase = .recording
    }

    private func stopRecording() {
        limit?.cancel()
        limit = nil
        recorder?.stop()
        recorder = nil
        if recordingURL != nil {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            recordingURL = nil
        }
    }

}
