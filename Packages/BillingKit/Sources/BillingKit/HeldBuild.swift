import Foundation

/// The one build a chat holds, from the request until it is counted or given
/// back. It decides only which of the two happens; `BuildAllowanceService`
/// stores the result.
public struct HeldBuild: Equatable, Sendable {
    /// Set aside for the build that is running.
    private var running: BuildAllowanceReservation?
    /// Trying again is a new attempt at the same sentence, so an answer that
    /// arrives late for a stopped one cannot settle the build that runs now.
    private var attempt: UUID?
    /// Could not be given back yet, because that could not be stored.
    private var owed: BuildAllowanceReservation?

    /// `recovered` is what a kept chat still named after a relaunch. Its build
    /// never arrived, so it only has to be given back.
    public init(recovered: BuildAllowanceReservation? = nil) {
        owed = recovered
    }

    /// What the kept chat has to name, so a relaunch can give it back.
    public var reservation: BuildAllowanceReservation? { running ?? owed }
    public var isRunning: Bool { running != nil }
    public var owesRefund: Bool { owed != nil }

    public mutating func start(_ reservation: BuildAllowanceReservation, attempt: UUID) {
        running = reservation
        self.attempt = attempt
    }

    /// The design of this attempt landed. It counts only when the chat is on disk
    /// with it. Otherwise a relaunch brings the unfinished turn back, and trying
    /// again would count a second time.
    public mutating func land(
        attempt: UUID, isStored: Bool,
        commit: (BuildAllowanceReservation) -> Void, refund: (BuildAllowanceReservation) -> Bool
    ) {
        guard let running, self.attempt == attempt else { return }
        guard isStored else {
            giveBack(attempt: attempt, refund: refund)
            return
        }
        self.running = nil
        self.attempt = nil
        commit(running)
    }

    /// Gives back what is held, or only the build of one attempt. `refund` returns
    /// false when it could not be stored; the build then stays owed.
    public mutating func giveBack(attempt: UUID? = nil, refund: (BuildAllowanceReservation) -> Bool) {
        if let attempt, attempt != self.attempt { return }
        if let running {
            self.running = nil
            self.attempt = nil
            owed = running
        }
        if let reservation = owed, refund(reservation) { owed = nil }
    }
}
