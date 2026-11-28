import Foundation

#if canImport(FoundationNetworking)
@_exported import FoundationNetworking

// Linux's FoundationNetworking has no `URLSession.bytes(for:)`, which every streaming provider uses.
// This fills it in with a delegate-based data task, matching the parts of Apple's API the providers rely on:
// iterating bytes, and `lines` (which, like Apple's, skips empty lines).
extension URLSession {
    public struct AsyncBytes: AsyncSequence, Sendable {
        public typealias Element = UInt8

        fileprivate let chunks: AsyncThrowingStream<Data, Error>

        public func makeAsyncIterator() -> Iterator {
            Iterator(chunks: chunks.makeAsyncIterator())
        }

        public struct Iterator: AsyncIteratorProtocol {
            fileprivate var chunks: AsyncThrowingStream<Data, Error>.AsyncIterator
            private var buffer = Data()
            private var index = 0

            fileprivate init(chunks: AsyncThrowingStream<Data, Error>.AsyncIterator) {
                self.chunks = chunks
            }

            public mutating func next() async throws -> UInt8? {
                while index >= buffer.count {
                    guard let chunk = try await chunks.next() else { return nil }
                    buffer = chunk
                    index = 0
                }
                let byte = buffer[buffer.startIndex + index]
                index += 1
                return byte
            }
        }

        public var lines: Lines { Lines(bytes: self) }

        public struct Lines: AsyncSequence, Sendable {
            public typealias Element = String
            fileprivate let bytes: AsyncBytes

            public func makeAsyncIterator() -> Iterator {
                Iterator(bytes: bytes.makeAsyncIterator())
            }

            public struct Iterator: AsyncIteratorProtocol {
                fileprivate var bytes: AsyncBytes.Iterator
                private var pendingCR = false

                fileprivate init(bytes: AsyncBytes.Iterator) {
                    self.bytes = bytes
                }

                public mutating func next() async throws -> String? {
                    var line: [UInt8] = []
                    while let byte = try await bytes.next() {
                        if pendingCR {
                            pendingCR = false
                            if byte == 0x0A { continue } // the \n of a \r\n
                        }
                        if byte == 0x0A || byte == 0x0D {
                            pendingCR = byte == 0x0D
                            if line.isEmpty { continue }
                            return String(decoding: line, as: UTF8.self)
                        }
                        line.append(byte)
                    }
                    return line.isEmpty ? nil : String(decoding: line, as: UTF8.self)
                }
            }
        }
    }

    /// Starts `request` and returns once the response headers arrive; the body streams through the returned bytes.
    public func bytes(for request: URLRequest) async throws -> (AsyncBytes, URLResponse) {
        let delegate = StreamingDelegate()
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        let task = session.dataTask(with: request)
        let (chunks, chunkContinuation) = AsyncThrowingStream<Data, Error>.makeStream()
        chunkContinuation.onTermination = { _ in
            task.cancel()
            session.finishTasksAndInvalidate()
        }
        let response: URLResponse = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { responseContinuation in
                delegate.start(response: responseContinuation, chunks: chunkContinuation)
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
        return (AsyncBytes(chunks: chunks), response)
    }
}

private final class StreamingDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var response: CheckedContinuation<URLResponse, Error>?
    private var chunks: AsyncThrowingStream<Data, Error>.Continuation?

    func start(response: CheckedContinuation<URLResponse, Error>, chunks: AsyncThrowingStream<Data, Error>.Continuation) {
        lock.withLock {
            self.response = response
            self.chunks = chunks
        }
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        let continuation = lock.withLock {
            defer { self.response = nil }
            return self.response
        }
        continuation?.resume(returning: response)
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let continuation = lock.withLock { chunks }
        continuation?.yield(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let (response, chunks) = lock.withLock {
            defer {
                self.response = nil
                self.chunks = nil
            }
            return (self.response, self.chunks)
        }
        // Failed before any headers: the caller of bytes(for:) gets the error.
        response?.resume(throwing: error ?? URLError(.badServerResponse))
        if let error {
            chunks?.finish(throwing: error)
        } else {
            chunks?.finish()
        }
        session.finishTasksAndInvalidate()
    }
}
#endif
