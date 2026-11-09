import AppKit

protocol ClockSoundPlaying: AnyObject {
    func clearPending()
    func play(forSecond second: Int)
    func playChime(times: Int)
}

/// Clock engine only. The app owns the single window and its two modes.
final class GlintController {
    let model: ClockModel
    init(model: ClockModel = ClockModel(), makePlayer: @escaping () -> any ClockSoundPlaying = { TickPlayer() }) {
        self.model = model; self.makePlayer = makePlayer
    }
    var soundAllowed: () -> Bool = { false }
    var postureReminder: () -> Void = {}
    private let makePlayer: () -> any ClockSoundPlaying
    private var audioPlayer: (any ClockSoundPlaying)?
    private var ticker: any ClockSoundPlaying {
        if let audioPlayer { return audioPlayer }
        let player = makePlayer(); audioPlayer = player; return player
    }
    private var lastMinute = -1
    private var lastHour = -1
    private lazy var availability = PostureAvailability(model:model)
    func start() { availability.start();scheduleNextTick() }
    func silence() { audioPlayer?.clearPending() }
    private func scheduleNextTick() {
        let now = Date().timeIntervalSinceReferenceDate
        let delay = max(0.01, floor(now) + 1 - now)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.tick(at: Date()); self?.scheduleNextTick()
        }
    }
    func tick(at date: Date) {
        model.date = date
        model.updateElapsed(at: date)
        let callActive = model.autoMuteInCalls && MicMonitor.isInputActive()
        if model.callActive != callActive { model.callActive = callActive }
        if model.stopwatchRunning { model.updateStopwatch(at: date) }
        let silent = model.soundSuppressed || !soundAllowed()
        if silent { silence() }
        if model.consumePostureReminder(at: date) {
            postureReminder()
            if !silent { ticker.playChime(times: 3) }
        }
        if model.updateFocus(at: date) {
            model.focusEndedTick += 1
            if !silent { ticker.playChime(times: 4) }
        }
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        let hour = c.hour ?? 0, minute = c.minute ?? 0
        let hourRolled = lastHour != -1 && hour != lastHour
        let minuteRolled = lastMinute != -1 && minute != lastMinute
        lastHour = hour; lastMinute = minute
        if model.consumeNudge(at: date) {
            model.nudgeTick += 1
            if !silent { ticker.playChime(times: 3) }
        } else if hourRolled {
            model.hourTick += 1
            if !silent { ticker.playChime(times: 2) }
        } else if minuteRolled {
            model.minuteTick += 1
            if !silent { ticker.playChime(times: 1) }
        } else if !silent { ticker.play(forSecond: c.second ?? 0) }
    }
}
