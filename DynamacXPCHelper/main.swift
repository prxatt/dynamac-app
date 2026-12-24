import Foundation

/// Accepts a connection only when the peer passes the signing check, then serves it
/// with a fresh helper object.
private final class ListenerGate: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        guard HelperConnectionSecurity.configure(connection) else { return false }
        connection.exportedInterface = NSXPCInterface(with: DynamacXPCHelperProtocol.self)
        connection.exportedObject = DynamacXPCHelper()
        connection.resume()
        return true
    }
}

private let gate = ListenerGate()
private let listener = NSXPCListener.service()
listener.delegate = gate
listener.resume()
