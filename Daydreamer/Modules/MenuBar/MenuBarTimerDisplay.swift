import Foundation

enum MenuBarTimerDisplay {
    static func format(remaining: TimeInterval, style: TimerDisplayStyle) -> String {
        let totalSeconds = max(0, Int(remaining))
        switch style {
        case .shortMinutes:
            let minutes = totalSeconds > 0 ? Int(ceil(Double(totalSeconds) / 60.0)) : 0
            return L10n.format("%lldm", minutes)
        case .fullTime:
            let minutes = totalSeconds / 60
            let seconds = totalSeconds % 60
            return "\(minutes):\(String(format: "%02d", seconds))"
        }
    }
}
