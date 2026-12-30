import Foundation

/// The one build a chat holds, from the request until it is counted or given
/// back. It decides only which of the two happens; `BuildAllowanceService`
/// stores the result.
public struct HeldBuild: Equatable, Sendable {
    /// Set aside for the build that is running.
    private var running: BuildAllowanceReservation?
    private var turnID: UUID?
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

    public mutating func start(_ reservation: BuildAllowanceReservation, turnID: UUID) {
        running = reservation
        self.turnID = turnID
    }

    /// The design of `turnID` landed. It counts only when the chat is on disk
    /// with it. Otherwise a relaunch brings the unfinished turn back, and trying
    /// again would count a second time.
    public mutating func land(
        turnID: UUID, isStored: Bool,
        commit: (BuildAllowanceReservation) -> Void, refund: (BuildAllowanceReservation) -> Bool
    ) {
        guard let running, self.turnID == turnID else { return }
        guard isStored else {
            giveBack(turnID: turnID, refund: refund)
            return
        }
        self.running = nil
        self.turnID = nil
        commit(running)
    }

    /// Gives back what is held, or only the build of `turnID`. `refund` returns
    /// false when it could not be stored; the build then stays owed.
    public mutating func giveBack(turnID: UUID? = nil, refund: (BuildAllowanceReservation) -> Bool) {
        if let turnID, turnID != self.turnID { return }
        if let running {
            self.running = nil
            self.turnID = nil
            owed = running
        }
        if let reservation = owed, refund(reservation) { owed = nil }
    }
}
