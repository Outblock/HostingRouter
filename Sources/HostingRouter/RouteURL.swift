import Foundation

/// A value a link can carry: a path segment (`u/:id`) or a query item (`?q=`).
///
/// Parsing is a static function, not an initializer: a public `init?(String)` on `UUID` or `Int` would make
/// `compactMap(UUID.init)` ambiguous in every app that imports this.
public protocol RouteParameter {
    static func parse(routeParameter: String) -> Self?
    var routeParameter: String { get }
}

extension String: RouteParameter {
    public static func parse(routeParameter: String) -> String? { routeParameter }
    public var routeParameter: String { self }
}

extension Int: RouteParameter {
    public static func parse(routeParameter: String) -> Int? { Int(routeParameter) }
    public var routeParameter: String { String(self) }
}

extension Double: RouteParameter {
    public static func parse(routeParameter: String) -> Double? { Double(routeParameter) }
    public var routeParameter: String { String(self) }
}

extension Bool: RouteParameter {
    public static func parse(routeParameter: String) -> Bool? {
        switch routeParameter.lowercased() {
        case "1", "true", "yes": true
        case "0", "false", "no": false
        default: nil
        }
    }
    public var routeParameter: String { self ? "true" : "false" }
}

extension UUID: RouteParameter {
    public static func parse(routeParameter: String) -> UUID? { UUID(uuidString: routeParameter) }
    public var routeParameter: String { uuidString.lowercased() }
}

extension RawRepresentable where RawValue: RouteParameter {
    public static func parse(routeParameter: String) -> Self? {
        RawValue.parse(routeParameter: routeParameter).flatMap(Self.init(rawValue:))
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

/// A route that can be written as a link and read back: what `restoresState` saves. `@RouteMap` adds it when any page
/// has a `path:`.
public protocol LinkableRoute: Route {
    /// The page a link opens; nil when none matches.
    init?(url: URL)
    /// This page's link path (`u/42`); nil for a page without one.
    var linkPath: String? { get }
}
