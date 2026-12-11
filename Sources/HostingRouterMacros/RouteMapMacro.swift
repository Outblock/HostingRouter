import Foundation
import SwiftCompilerPlugin
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

@main
struct HostingRouterPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [RouteMapMacro.self, PageMacro.self]
}

/// `@Page` only marks a case for `@RouteMap`; it writes nothing itself.
public struct PageMacro: PeerMacro {
    public static func expansion(of node: AttributeSyntax, providingPeersOf declaration: some DeclSyntaxProtocol,
                                 in context: some MacroExpansionContext) throws -> [DeclSyntax] {
        guard declaration.is(EnumCaseDeclSyntax.self) else {
            throw MacroError("@Page goes on a case of a @RouteMap enum", at: node)
        }
        return []
    }
}

public struct RouteMapMacro: MemberMacro, ExtensionMacro {
    /// One `@Page` case.
    struct PageCase {
        struct Value {
            let label: String?
            let type: String
            /// The name it's bound to in a `switch`: its label, or `_0`, `_1`… for unlabeled ones.
            let binding: String
            var optional: Bool { type.hasSuffix("?") }
            var wrapped: String { optional ? String(type.dropLast()).trimmingCharacters(in: .whitespaces) : type }
        }
        let name: String
        let view: String
        let path: String?
        let presentation: String?
        let values: [Value]
        let node: Syntax

        var pattern: String { values.isEmpty ? ".\(name)" : ".\(name)(\(values.map { "let \($0.binding)" }.joined(separator: ", ")))" }
        var call: String { "\(view)(\(values.map { v in v.label.map { "\($0): \(v.binding)" } ?? v.binding }.joined(separator: ", ")))" }
    }

    public static func expansion(of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
                                 providingExtensionsOf type: some TypeSyntaxProtocol, conformingTo protocols: [TypeSyntax],
                                 in context: some MacroExpansionContext) throws -> [ExtensionDeclSyntax] {
        guard let enumDecl = declaration.as(EnumDeclSyntax.self) else { return [] }
        // Pages with links make it a LinkableRoute too: what state restoration saves.
        // (Only when the links are valid: otherwise the member macro writes no init?(url:) to conform with.)
        let linkedPages = ((try? pageCases(of: enumDecl)) ?? []).filter { $0.path != nil }
        let linked = !linkedPages.isEmpty && linkedPages.allSatisfy { (try? check($0)) != nil }
        let conformances = linked ? "HostingRouter.Route, HostingRouter.LinkableRoute" : "HostingRouter.Route"
        return [try ExtensionDeclSyntax("extension \(type.trimmed): \(raw: conformances) {}")]
    }

    public static func expansion(of node: AttributeSyntax, providingMembersOf declaration: some DeclGroupSyntax,
                                 conformingTo protocols: [TypeSyntax], in context: some MacroExpansionContext) throws -> [DeclSyntax] {
        guard let enumDecl = declaration.as(EnumDeclSyntax.self) else {
            throw MacroError("@RouteMap goes on an enum", at: node)
        }
        let access = enumDecl.modifiers.contains { ["public", "package"].contains($0.name.text) }
            ? (enumDecl.modifiers.first { ["public", "package"].contains($0.name.text) }!.name.text + " ") : ""
        let cases = try pageCases(of: enumDecl)
        guard !cases.isEmpty else { throw MacroError("@RouteMap needs at least one @Page case", at: node) }

        var members: [DeclSyntax] = []

        // page
        let pageSwitch = cases.map { "case \($0.pattern): \($0.call)" }.joined(separator: "\n")
        members.append("""
        @MainActor @ViewBuilder \(raw: access)var page: some SwiftUI.View {
            switch self {
            \(raw: pageSwitch)
            }
        }
        """)

        // presentation
        let presented = cases.filter { $0.presentation != nil }
        if !presented.isEmpty {
            var lines = presented.map { "case .\($0.name): \($0.presentation!)" }
            if presented.count < cases.count { lines.append("default: .push") }
            members.append("""
            @MainActor \(raw: access)var presentation: HostingRouter.RoutePresentation {
                switch self {
                \(raw: lines.joined(separator: "\n"))
                }
            }
            """)
        }

        // Kind
        members.append("""
        /// Every page of this map, for tests that cover them all.
        \(raw: access)enum Kind: String, CaseIterable, Sendable {
            \(raw: cases.map { "case \($0.name)" }.joined(separator: "\n"))
        }
        """)
        let kindLines = cases.map { "case .\($0.name): .\($0.name)" }.joined(separator: "\n")
        members.append("""
        \(raw: access)var kind: Kind {
            switch self {
            \(raw: kindLines)
            }
        }
        """)

        // Links
        let linked = cases.filter { $0.path != nil }
        let patterns = linked.map { "    .\($0.name): \(literal($0.path!))," }.joined(separator: "\n")
        members.append("""
        /// The link pattern of each page that has one.
        \(raw: access)static let linkPatterns: [Kind: String] = \(raw: linked.isEmpty ? "[:]" : "[\n\(patterns)\n]")
        """)
        guard !linked.isEmpty else { return members }

        for page in linked { try check(page) }
        let parsers = linked.map(parser).joined(separator: "\n    ")
        members.append("""
        /// The page a link opens, by the `path:` patterns; nil when none matches.
        \(raw: access)init?(url: Foundation.URL) {
            \(raw: parsers)
            return nil
        }
        """)
        var pathLines = linked.map { page -> String in
            let values = page.values.map { value in
                "\(literal(value.label!)): \(value.binding)\(value.optional ? "?" : "").routeParameter"
            }
            return "case \(page.pattern): HostingRouter.RouteURL.build(\(literal(page.path!)), [\(values.isEmpty ? ":" : values.joined(separator: ", "))])"
        }
        if linked.count < cases.count { pathLines.append("default: nil") }
        members.append("""
        /// This page's link path (`u/42`); nil for a page without a `path:`.
        \(raw: access)var linkPath: String? {
            switch self {
            \(raw: pathLines.joined(separator: "\n"))
            }
        }
        """)
        return members
    }

    // MARK: Reading the enum

    private static func pageCases(of decl: EnumDeclSyntax) throws -> [PageCase] {
        var pages: [PageCase] = []
        for member in decl.memberBlock.members {
            guard let caseDecl = member.decl.as(EnumCaseDeclSyntax.self) else { continue }
            guard let attribute = caseDecl.attributes.lazy.compactMap({ $0.as(AttributeSyntax.self) })
                .first(where: { $0.attributeName.trimmedDescription == "Page" }) else {
                throw MacroError("every case of a @RouteMap enum needs @Page(SomeView.self)", at: caseDecl)
            }
            guard caseDecl.elements.count == 1, let element = caseDecl.elements.first else {
                throw MacroError("one case per @Page", at: caseDecl)
            }
            let arguments = attribute.arguments?.as(LabeledExprListSyntax.self) ?? []
            guard let first = arguments.first, first.label == nil,
                  let member = first.expression.as(MemberAccessExprSyntax.self), member.declName.baseName.text == "self",
                  let base = member.base else {
                throw MacroError("@Page's first argument is the view type: @Page(ProfileView.self)", at: attribute)
            }
            var path: String?
            var presentation: String?
            for argument in arguments.dropFirst() {
                switch argument.label?.text {
                case "path":
                    guard let string = argument.expression.as(StringLiteralExprSyntax.self),
                          string.segments.count == 1, let segment = string.segments.first?.as(StringSegmentSyntax.self) else {
                        throw MacroError("path: is a plain string literal", at: argument)
                    }
                    path = segment.content.text
                case "presentation":
                    presentation = argument.expression.trimmedDescription
                default:
                    throw MacroError("unknown @Page argument", at: argument)
                }
            }
            let values = (element.parameterClause?.parameters ?? []).enumerated().map { index, parameter in
                let label = parameter.firstName.flatMap { $0.text == "_" ? nil : $0.text }
                return PageCase.Value(label: label, type: parameter.type.trimmedDescription, binding: label ?? "_\(index)")
            }
            pages.append(PageCase(name: element.name.text, view: base.trimmedDescription, path: path,
                                  presentation: presentation, values: values, node: Syntax(caseDecl)))
        }
        return pages
    }

    private static func check(_ page: PageCase) throws {
        if page.values.contains(where: { $0.label == nil }) {
            throw MacroError("a case with a path: labels its values (case profile(id: UUID)), so the link can name them", at: page.node)
        }
        let labels = Set(page.values.compactMap(\.label))
        for part in page.path!.split(separator: "/") where part.hasPrefix(":") {
            let name = String(part.dropFirst())
            guard labels.contains(name) else {
                throw MacroError("path names :\(name), which \(page.name) has no value for", at: page.node)
            }
            if page.values.first(where: { $0.label == name })!.optional {
                throw MacroError(":\(name) is in the path, so it can't be optional; optional values go in the query", at: page.node)
            }
        }
    }

    // MARK: Writing

    /// One `if` per page: the pattern matches, every required value parses, then the case.
    private static func parser(_ page: PageCase) -> String {
        let required = page.values.filter { !$0.optional }
        let optional = page.values.filter(\.optional)
        var conditions = ["let values = HostingRouter.RouteURL.match(url, \(literal(page.path!)))"]
        conditions += required.map { "let \($0.binding) = values[\(literal($0.label!))].flatMap(\($0.type).parse(routeParameter:))" }
        let lets = optional.map { "let \($0.binding) = values[\(literal($0.label!))].flatMap(\($0.wrapped).parse(routeParameter:))" }
        let made = page.values.isEmpty ? ".\(page.name)" : ".\(page.name)(\(page.values.map { "\($0.label!): \($0.binding)" }.joined(separator: ", ")))"
        // Indented relative to the `if`: the interpolation shifts every line after the first by the `if`'s own indent.
        let body = (lets + ["self = \(made)", "return"]).map { "        " + $0 }.joined(separator: "\n")
        return "if \(conditions.joined(separator: ", ")) {\n\(body)\n    }"
    }

    private static func literal(_ string: String) -> String {
        "\"" + string.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}

struct MacroError: Error, DiagnosticMessage {
    let message: String
    let node: Syntax
    var diagnosticID: MessageID { MessageID(domain: "HostingRouter", id: "macro") }
    var severity: DiagnosticSeverity { .error }

    init(_ message: String, at node: some SyntaxProtocol) {
        self.message = message
        self.node = Syntax(node)
    }
}
