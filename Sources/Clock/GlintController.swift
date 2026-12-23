import AppKit
protocol ClockSoundPlaying: AnyObject { func clearPending()
    func play(forSecond second: Int)
    func playChime(times: Int) }
final class GlintController { let model: ClockModel
    init(model: ClockModel = ClockModel(), makePlayer: @escaping () -> any ClockSoundPlaying = { TickPlayer() },
         isMicrophoneActive: @escaping () -> Bool = MicMonitor.isInputActive) {
        self.model = model
        self.makePlayer = makePlayer
        self.isMicrophoneActive = isMicrophoneActive
    }
    var soundAllowed: () -> Bool = { false }
    private let isMicrophoneActive: () -> Bool
    var postureReminder: () -> Void = {}
    private let makePlayer: () -> any ClockSoundPlaying
    private var audioPlayer: (any ClockSoundPlaying)?
    private var ticker: any ClockSoundPlaying { if let audioPlayer { return audioPlayer }
        let player = makePlayer(); audioPlayer = player; return player }
    private var lastMinute = -1
    private var lastHour = -1
    private var started = false
    private lazy var availability = PostureAvailability(model:model)
    func start() { guard !started else { return }
        started = true
        availability.start(); scheduleNextTick() }
    func silence() { audioPlayer?.clearPending() }
    private func scheduleNextTick() { let now = Date().timeIntervalSinceReferenceDate
        let delay = max(0.01, floor(now) + 1 - now)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.tick(at: Date()); self?.scheduleNextTick() } }
    func tick(at date: Date) { model.date = date
        model.updateElapsed(at: date)
        let soundEligible = !model.muted && soundAllowed()
        if soundEligible {
            let callActive = isMicrophoneActive()
            if model.callActive != callActive { model.callActive = callActive }
        } else if model.callActive {
            model.callActive = false
        }
        let silent = model.soundSuppressed || !soundAllowed()
        if silent { silence() }
        if model.consumePostureReminder(at: date) { postureReminder()
            if !silent { ticker.playChime(times: 3) } }
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: date); let hour = c.hour ?? 0, minute = c.minute ?? 0; let hourRolled = lastHour != -1 && hour != lastHour
        let minuteRolled = lastMinute != -1 && minute != lastMinute; lastHour = hour; lastMinute = minute
        if model.consumeNudge(at: date) { model.nudgeTick += 1
            if !silent { ticker.playChime(times: 3) }
        } else if hourRolled { model.hourTick += 1
            if !silent { ticker.playChime(times: 2) }
        } else if minuteRolled { model.minuteTick += 1
            if !silent { ticker.playChime(times: 1) }
        } else if !silent { ticker.play(forSecond: c.second ?? 0) } } }
