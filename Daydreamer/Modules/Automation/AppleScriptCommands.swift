import Foundation

/// Base of the commands declared in Daydreamer.sdef, which refers to the subclasses by their `@objc` names.
class RouterScriptCommand: NSScriptCommand {
    /// Returns the command's result, if it has one.
    @MainActor
    func run(_ router: AppCommandRouter) throws -> String? { nil }

    override func performDefaultImplementation() -> Any? {
        MainActor.assumeIsolated { // Cocoa Scripting runs commands on the main thread
            do {
                return try run(.shared)
            } catch {
                scriptErrorNumber = errAEEventFailed
                scriptErrorString = error.localizedDescription
                return nil
            }
        }
    }
}

@objc(DaydreamerStartTimerCommand)
final class StartTimerCommand: RouterScriptCommand {
    override func run(_ router: AppCommandRouter) throws -> String? { try router.startTimer(); return nil }
}

@objc(DaydreamerStopTimerCommand)
final class StopTimerCommand: RouterScriptCommand {
    override func run(_ router: AppCommandRouter) throws -> String? { try router.stopTimer(); return nil }
}

@objc(DaydreamerStartBreakCommand)
final class StartBreakCommand: RouterScriptCommand {
    override func run(_ router: AppCommandRouter) throws -> String? { try router.startBreak(); return nil }
}

@objc(DaydreamerPostponeBreakCommand)
final class PostponeBreakCommand: RouterScriptCommand {
    override func run(_ router: AppCommandRouter) throws -> String? {
        try router.postponeBreak(minutes: evaluatedArguments?["minutes"] as? Int ?? 5)
        return nil
    }
}

@objc(DaydreamerSkipBreakCommand)
final class SkipBreakCommand: RouterScriptCommand {
    override func run(_ router: AppCommandRouter) throws -> String? { try router.skipBreak(); return nil }
}

@objc(DaydreamerTogglePaperCommand)
final class TogglePaperCommand: RouterScriptCommand {
    override func run(_ router: AppCommandRouter) throws -> String? { try router.togglePaper(); return nil }
}

@objc(DaydreamerCyclePaperCommand)
final class CyclePaperCommand: RouterScriptCommand {
    override func run(_ router: AppCommandRouter) throws -> String? { try router.cyclePaper(); return nil }
}

@objc(DaydreamerToggleDeskLampCommand)
final class ToggleDeskLampCommand: RouterScriptCommand {
    override func run(_ router: AppCommandRouter) throws -> String? { try router.toggleDeskLamp(); return nil }
}

@objc(DaydreamerToggleFocusCommand)
final class ToggleFocusCommand: RouterScriptCommand {
    override func run(_ router: AppCommandRouter) throws -> String? { try router.toggleFocus(); return nil }
}

@objc(DaydreamerGetStatusCommand)
final class GetStatusCommand: RouterScriptCommand {
    override func run(_ router: AppCommandRouter) throws -> String? { try router.statusSnapshot().json() }
}
