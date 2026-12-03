/// Runs paste jobs one after another, in the order they arrive. A paste is
/// a clipboard write and a Cmd+V with waits in between, so two at once would
/// mix their steps up (bug 12).
@MainActor
final class PasteQueue {
    private var last: Task<Void, Never>?

    func enqueue(_ job: @escaping @MainActor () async -> Void) {
        let previous = last
        last = Task { @MainActor in
            await previous?.value
            await job()
        }
    }

    /// Returns once every job queued so far has finished. For tests.
    func waitUntilIdle() async {
        await last?.value
    }
}
