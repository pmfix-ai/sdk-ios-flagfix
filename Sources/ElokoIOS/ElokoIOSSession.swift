import Eloko
import Foundation
import Network
import UIKit

/// Connectivité iOS via `NWPathMonitor`.
public final class ElokoPathConnectivity: ElokoConnectivity {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "eloko.ios.connectivity")
    private let lock = NSLock()
    private var online = true
    private var listeners: [(Bool) -> Void] = []

    public init() {
        monitor.pathUpdateHandler = { [weak self] path in
            self?.publish(path.status == .satisfied)
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }

    public var isOnline: Bool {
        lock.lock()
        defer { lock.unlock() }
        return online
    }

    public func observe(_ listener: @escaping (Bool) -> Void) -> () -> Void {
        lock.lock()
        listeners.append(listener)
        let value = online
        lock.unlock()
        listener(value)
        return { [weak self] in
            self?.lock.lock()
            self?.listeners.removeAll { $0 as AnyObject === listener as AnyObject }
            self?.lock.unlock()
        }
    }

    private func publish(_ online: Bool) {
        lock.lock()
        self.online = online
        let current = listeners
        lock.unlock()
        current.forEach { $0(online) }
    }
}

/// Branche le client Swift sur iOS : disque, réseau, passage en arrière-plan.
///
/// Au retour au premier plan, les flags sont rechargés et la file est envoyée
/// si le chemin réseau est disponible. En arrière-plan, `flush` est appelé tout de suite.
public final class ElokoIOSSession {
    public let client: ElokoClient
    /// Moteur des questionnaires in-app, si `surveys` est activé (mode headless via `onSurvey`).
    public let surveys: ElokoSurveys?
    private var observers: [NSObjectProtocol] = []
    private var stopConnectivity: (() -> Void)?

    public init(
        clientKey: String,
        apiHost: String,
        defaultFlags: [String: Any] = [:],
        directory: URL? = nil,
        surveys surveysEnabled: Bool = false,
        locale: String? = nil
    ) {
        let folder = directory ?? ElokoIOSSession.defaultDirectory()
        let storage = ElokoFileStorage(directory: folder)
        let connectivity = ElokoPathConnectivity()
        client = ElokoClient(
            sdkKey: clientKey,
            apiHost: apiHost,
            mode: "client",
            defaultFlags: defaultFlags,
            storage: storage,
            connectivity: connectivity
        )
        let surveys = surveysEnabled ? ElokoSurveys(client: client, platform: "IOS", locale: locale) : nil
        self.surveys = surveys
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [client] _ in
            _ = try? client.flush()
        })
        observers.append(center.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [client] _ in
            DispatchQueue.global(qos: .utility).async {
                try? client.refreshFlags()
                _ = try? client.flush()
                surveys?.refresh()
            }
        })
        stopConnectivity = connectivity.observe { [client] online in
            client.setOnline(online)
        }
    }

    /// Bloquant (réseau) : ne pas appeler sur le thread principal.
    public func start() throws {
        try client.start()
        surveys?.start()
        surveys?.refresh()
    }

    public func stop() {
        stopConnectivity?()
        stopConnectivity = nil
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        surveys?.stop()
        _ = client.shutdown()
    }

    private static func defaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("eloko", isDirectory: true)
    }
}
