import Foundation
import Synchronization

/// Realtime sockets on `URLSessionWebSocketTask`, set up like Android's socket client
/// (`client.newBuilder().readTimeout(0).pingInterval(30 s)`): reads never time out, and a protocol
/// ping every 30 seconds finds dead sockets, failing one whose last ping went unanswered.
///
/// Built from the app's session configuration (User-Agent included), with its request timeout
/// lifted so an idle socket isn't dropped; the handshake keeps a timeout of its own.
final class URLSessionRealtimeTransport: RealtimeTransport {
    private let session: URLSession
    private let router: RealtimeSocketRouter
    private let pingInterval: Duration
    private let handshakeTimeout: Duration

    init(
        session base: URLSession,
        pingInterval: Duration = .seconds(RealtimeConnection.pingSeconds),
        handshakeTimeout: Duration = .seconds(20)
    ) {
        let configuration = base.configuration
        configuration.timeoutIntervalForRequest = TimeInterval(Int32.max)
        router = RealtimeSocketRouter()
        session = URLSession(configuration: configuration, delegate: router, delegateQueue: nil)
        self.pingInterval = pingInterval
        self.handshakeTimeout = handshakeTimeout
    }

    deinit {
        session.invalidateAndCancel()
    }

    func connect(_ request: URLRequest) -> any RealtimeSocket {
        URLSessionRealtimeSocket(
            task: session.webSocketTask(with: request),
            router: router,
            pingInterval: pingInterval,
            handshakeTimeout: handshakeTimeout
        )
    }
}

/// One `URLSessionWebSocketTask` as a `RealtimeSocket`.
private final class URLSessionRealtimeSocket: RealtimeSocket {
    private struct State {
        var opened = false
        var finished = false
        var awaitingPong = false
        var loops: [Task<Void, Never>] = []
    }

    let events: AsyncStream<RealtimeSocketEvent>
    private let continuation: AsyncStream<RealtimeSocketEvent>.Continuation
    private let task: URLSessionWebSocketTask
    private let router: RealtimeSocketRouter
    private let pingInterval: Duration
    private let state = Mutex(State())

    init(task: URLSessionWebSocketTask, router: RealtimeSocketRouter, pingInterval: Duration, handshakeTimeout: Duration) {
        (events, continuation) = AsyncStream.makeStream(of: RealtimeSocketEvent.self)
        self.task = task
        self.router = router
        self.pingInterval = pingInterval
        router.register(self, for: task.taskIdentifier)
        let timeout = Task { [weak self] in
            try? await Task.sleep(for: handshakeTimeout)
            guard !Task.isCancelled, let self, !self.state.withLock({ $0.opened }) else { return }
            self.task.cancel()
            self.finish(.failed(status: nil, retryAfter: nil))
        }
        state.withLock { $0.loops.append(timeout) }
        task.resume()
    }

    func close(code: Int) {
        task.cancel(with: URLSessionWebSocketTask.CloseCode(rawValue: code) ?? .normalClosure, reason: nil)
    }

    // MARK: Delegate callbacks, through the router

    func didOpen() {
        let fresh = state.withLock { state -> Bool in
            guard !state.finished, !state.opened else { return false }
            state.opened = true
            return true
        }
        guard fresh else { return }
        continuation.yield(.opened)
        let receiving = Task { [weak self] in
            guard let self else { return }
            await self.receiveLoop()
        }
        let pinging = Task { [weak self, pingInterval] in
            while !Task.isCancelled {
                try? await Task.sleep(for: pingInterval)
                guard !Task.isCancelled, let self else { return }
                self.ping()
            }
        }
        state.withLock { $0.loops += [receiving, pinging] }
    }

    func didClose(code: Int) {
        finish(.closed(code: code))
    }

    func didComplete(error: (any Error)?, response: URLResponse?) {
        guard error != nil else {
            finish(.closed(code: task.closeCode.rawValue))
            return
        }
        let http = response as? HTTPURLResponse
        finish(.failed(status: http?.statusCode, retryAfter: http?.value(forHTTPHeaderField: "Retry-After")))
    }

    // MARK: Private

    private func receiveLoop() async {
        while !Task.isCancelled {
            do {
                switch try await task.receive() {
                case let .string(text): continuation.yield(.message(text))
                case .data: break
                @unknown default: break
                }
            } catch {
                // The close or failure callback follows and finishes the stream.
                return
            }
        }
    }

    /// OkHttp's ping: when the last one is still unanswered, the socket is dead.
    private func ping() {
        let unanswered = state.withLock { state -> Bool in
            if state.awaitingPong { return true }
            state.awaitingPong = true
            return false
        }
        if unanswered {
            task.cancel(with: .goingAway, reason: nil)
            finish(.failed(status: nil, retryAfter: nil))
            return
        }
        task.sendPing { [weak self] error in
            guard error == nil else { return }
            self?.state.withLock { $0.awaitingPong = false }
        }
    }

    private func finish(_ event: RealtimeSocketEvent) {
        let loops = state.withLock { state -> [Task<Void, Never>]? in
            guard !state.finished else { return nil }
            state.finished = true
            defer { state.loops.removeAll() }
            return state.loops
        }
        guard let loops else { return }
        for loop in loops { loop.cancel() }
        router.unregister(task.taskIdentifier)
        continuation.yield(event)
        continuation.finish()
    }
}

/// The session's delegate: hands each task's callbacks to its socket.
private final class RealtimeSocketRouter: NSObject, URLSessionWebSocketDelegate, Sendable {
    private let sockets = Mutex<[Int: URLSessionRealtimeSocket]>([:])

    func register(_ socket: URLSessionRealtimeSocket, for taskIdentifier: Int) {
        sockets.withLock { $0[taskIdentifier] = socket }
    }

    func unregister(_ taskIdentifier: Int) {
        sockets.withLock { _ = $0.removeValue(forKey: taskIdentifier) }
    }

    private func socket(_ task: URLSessionTask) -> URLSessionRealtimeSocket? {
        sockets.withLock { $0[task.taskIdentifier] }
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        socket(webSocketTask)?.didOpen()
    }

    func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didCloseWith closeCode: URLSessionWebSocketTask.CloseCode,
        reason: Data?
    ) {
        socket(webSocketTask)?.didClose(code: closeCode.rawValue)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        socket(task)?.didComplete(error: error, response: task.response)
    }
}
