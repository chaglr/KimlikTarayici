import Foundation

public enum ESCLError: LocalizedError {
    case unreachable(String)
    case certificateChanged
    /// The secure (HTTPS) connection could not be set up at all; the caller may fall back to plain HTTP.
    case tlsUnavailable
    case busy
    case rejected(Int)
    case missingJob
    case invalidResponse
    case noDocument
    case timedOut
    /// The scanner answered with more data than any legitimate reply of that kind. Reuses the invalid-response message.
    case responseTooLarge
    /// The job request may or may not have reached the scanner (connection lost); not retried to avoid a duplicate scan.
    case indeterminateJob(String)
    /// The scanner delivered a cut-off image (connection dropped mid-transfer). Reuses the invalid-response message.
    case incompleteDocument
    /// A sheet-fed scanner was asked for a scan of its glass, which it does not have.
    case noGlass
    /// A different device answered at the remembered scanner's saved address; it was not used.
    case identityChanged

    public var errorDescription: String? {
        switch self {
        case .unreachable(let detail): loc("""
            Could not connect to the scanner. Is the printer on and on the same network as the Mac? (\(detail))
            """)
        case .indeterminateJob(let detail): loc("""
            Could not connect to the scanner. Is the printer on and on the same network as the Mac? (\(detail))
            """)
        case .certificateChanged: loc("""
            The scanner’s certificate has changed. The connection was blocked. \
            Verify the scanner before resetting its saved certificate.
            """)
        case .tlsUnavailable: loc("The scanner's secure (HTTPS) connection could not be set up.")
        case .busy: loc("The scanner is busy. If another job is running on the printer, wait for it to finish.")
        case .rejected(let code): loc("The scanner rejected the request (HTTP \(code)).")
        case .missingJob: loc("The scanner did not start the scan job.")
        case .invalidResponse, .incompleteDocument, .responseTooLarge: loc("The scanner sent an invalid response.")
        case .noDocument: loc("The scanner sent no image. Check that the lid is closed and the glass is not empty.")
        case .noGlass: loc("This scanner has no glass, only a feeder. Use Documents to scan pages through the feeder.")
        case .timedOut: loc("The scan timed out.")
        case .identityChanged: loc("""
            A different device answers at the scanner's saved address, so it was not used. \
            Turn the scanner on or choose it again in Settings.
            """)
        }
    }
}
