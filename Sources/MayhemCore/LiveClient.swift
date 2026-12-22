import Foundation
import Security

/// Trust Riot's local game certificate only on the fixed loopback connection.
public final class LiveClient: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private static let endpoint = URL(string: "https://127.0.0.1:2999/liveclientdata/allgamedata")!
    public func fetch() async throws -> Game {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 2
        config.timeoutIntervalForResource = 3
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.connectionProxyDictionary = [:]
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(from: Self.endpoint)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try Game.read(data)
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask,
                           willPerformHTTPRedirection response: HTTPURLResponse,
                           newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    public func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                           completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let space = challenge.protectionSpace
        guard space.host == "127.0.0.1", space.port == 2999,
              space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = space.serverTrust,
              let url = Catalog.resources.url(forResource: "riotgames", withExtension: "cer"),
              let data = try? Data(contentsOf: url),
              let root = SecCertificateCreateWithData(nil, data as CFData),
              SecTrustSetAnchorCertificates(trust, [root] as CFArray) == errSecSuccess,
              SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess,
              SecTrustSetNetworkFetchAllowed(trust, false) == errSecSuccess,
              evaluate(trust) else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }
}

/// Riot issues a long-lived private rclient certificate. Check the private
/// chain, validity dates and exact game identity on the fixed loopback socket.
private func evaluate(_ trust: SecTrust) -> Bool {
    guard SecTrustSetPolicies(trust, SecPolicyCreateBasicX509()) == errSecSuccess,
          SecTrustEvaluateWithError(trust, nil),
          let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
          let leaf = chain.first, chain.count >= 2 else { return false }
    var name: CFString?
    return SecCertificateCopyCommonName(leaf, &name) == errSecSuccess && name as String? == "rclient"
}
