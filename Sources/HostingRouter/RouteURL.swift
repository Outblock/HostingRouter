import Foundation

/// A value a link can carry: a path segment (`u/:id`) or a query item (`?q=`).
public protocol RouteParameter {
    init?(routeParameter: String)
    var routeParameter: String { get }
}

extension String: RouteParameter {
    public init?(routeParameter: String) { self = routeParameter }
    public var routeParameter: String { self }
}

extension Int: RouteParameter {
    public init?(routeParameter: String) { self.init(routeParameter) }
    public var routeParameter: String { String(self) }
}

extension Double: RouteParameter {
    public init?(routeParameter: String) { self.init(routeParameter) }
    public var routeParameter: String { String(self) }
}

extension Bool: RouteParameter {
    public init?(routeParameter: String) {
        switch routeParameter.lowercased() {
        case "1", "true", "yes": self = true
        case "0", "false", "no": self = false
        default: return nil
        }
    }
    public var routeParameter: String { self ? "true" : "false" }
}

extension UUID: RouteParameter {
    public init?(routeParameter: String) { self.init(uuidString: routeParameter) }
    public var routeParameter: String { uuidString.lowercased() }
}

extension RawRepresentable where RawValue: RouteParameter {
    public init?(routeParameter: String) {
        guard let raw = RawValue(routeParameter: routeParameter) else { return nil }
        self.init(rawValue: raw)
    }
    public var routeParameter: String { rawValue.routeParameter }
}

/// Link patterns: `"u/:id"` matches `myapp://u/42` and `https://example.com/u/42`. With a custom scheme the host is
/// the first segment; on the web it's the site and only the path counts. Names a pattern doesn't place come from the
/// query (`"search"` with `q` reads `?q=`).
public enum RouteURL {
    /// The segments a pattern is matched against.
    public static func segments(_ url: URL) -> [String] {
        let path = url.pathComponents.filter { $0 != "/" }
        guard let scheme = url.scheme?.lowercased(), scheme != "http", scheme != "https", let host = url.host(), !host.isEmpty
        else { return path }
        return [host] + path
    }

    /// The values a link gives a pattern's names (path first, then query items); nil when the path doesn't match.
    public static func match(_ url: URL, _ pattern: String) -> [String: String]? {
        let wanted = pattern.split(separator: "/").map(String.init)
        let got = segments(url)
        guard wanted.count == got.count else { return nil }
        var values: [String: String] = [:]
        for item in URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [] {
            if let value = item.value { values[item.name] = value }
        }
        for (want, segment) in zip(wanted, got) {
            if want.hasPrefix(":") { values[String(want.dropFirst())] = segment.removingPercentEncoding ?? segment }
            else if want.lowercased() != segment.lowercased() { return nil }
        }
        return values
    }

    /// A pattern filled in: `"u/:id"` with `["id": "42"]` → `"u/42"`. Names it doesn't place go to the query; nil
    /// values are left out.
    public static func build(_ pattern: String, _ values: [String: String?]) -> String {
        var rest = values
        let path = pattern.split(separator: "/").map { part -> String in
            guard part.hasPrefix(":") else { return String(part) }
            let name = String(part.dropFirst())
            let value = rest.removeValue(forKey: name) ?? nil
            return (value ?? "").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(["/"])) ?? ""
        }.joined(separator: "/")
        let query = rest.compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } }
            .sorted { $0.name < $1.name }
        guard !query.isEmpty else { return path }
        var components = URLComponents()
        components.queryItems = query
        return path + "?" + (components.percentEncodedQuery ?? "")
    }
}
