#if !canImport(os)
import Foundation

/// Stands in for the system lock on Linux, where CI runs the sync tests next
/// to a real Postgres. Never compiled into the app.
final class OSAllocatedUnfairLock<State>: @unchecked Sendable {
  private let lock = NSLock()
  private var state: State

  init(initialState: State) { state = initialState }

  func withLock<R>(_ body: (inout State) throws -> R) rethrows -> R {
    lock.lock()
    defer { lock.unlock() }
    return try body(&state)
  }
}
#endif
